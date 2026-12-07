import 'dart:async';
import 'layanan_email.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/foundation.dart';
import '../../core/theme/app_constants.dart';

// Model satu notifikasi untuk pengguna yang sedang login
class ModelNotifikasi {
  final String id;
  final String judul;
  final String isi;
  final String tipe; // 'anggota' | 'jabatan' | 'usulan'
  final DateTime waktu;
  final bool dibaca;
  final String refId; // ID data yang dimaksud (usulan / kegiatan), boleh kosong

  ModelNotifikasi({
    required this.id,
    required this.judul,
    required this.isi,
    required this.tipe,
    required this.waktu,
    required this.dibaca,
    this.refId = '',
  });
}

// Sinyal pindah tab untuk halaman utama (HalamanBerandaAdmin).
// Halaman notifikasi mengisi nilainya, halaman utama mendengarkan lalu pindah tab.
// Indeks tab: 0 Beranda, 1 Kegiatan, 2 Usulan, 3 Jadwal, 4 Anggota, 5 Galeri
class NavigasiNotifikasi {
  static final ValueNotifier<int?> tabTujuan = ValueNotifier<int?>(null);
  // ID usulan yang ingin langsung dibuka detailnya
  static final ValueNotifier<String?> usulanDibuka = ValueNotifier<String?>(null);
  // uid anggota yang ingin langsung ditampilkan di tab Anggota
  static final ValueNotifier<String?> anggotaDibuka = ValueNotifier<String?>(null);
}

// Notifikasi in-app berbasis Cloud Firestore (koleksi 'notifikasi').
//
// Setiap dokumen punya field `penerima` berisi kunci tujuan:
//   'uid:<uid>'   -> satu orang tertentu
//   'role:<Peran>' -> semua pemegang peran/jabatan tertentu (mis. 'role:Ketua')
//   'pengurus'    -> seluruh jajaran pengurus (semua peran selain Anggota)
// Status baca disimpan per orang di `dibacaOleh` (array uid).
class LayananNotifikasi {
  static CollectionReference<Map<String, dynamic>> get _col =>
      FirebaseFirestore.instance.collection('notifikasi');

  // Pembuat kunci penerima
  static String keUid(String uid) => 'uid:$uid';
  static String kePeran(String peran) => 'role:$peran';
  static const String kePengurus = 'pengurus';
  static const String keSemua = 'semua';

  // Kirim notifikasi. Kegagalan kirim tidak boleh menggagalkan aksi utama,
  // jadi hanya dicatat ke log.
  static Future<void> kirim({
    required List<String> penerima,
    required String judul,
    required String isi,
    required String tipe,
    String? refId,
  }) async {
    try {
      if (FirebaseAuth.instance.currentUser != null) {
        await _col.add({
          'penerima': penerima,
          'judul': judul,
          'isi': isi,
          'tipe': tipe,
          'refId': refId ?? '',
          'dibacaOleh': <String>[],
          'dibuatOleh': FirebaseAuth.instance.currentUser?.uid,
          'createdAt': FieldValue.serverTimestamp(),
        });
      }

      // Kirim juga ke email penerima. Tidak ditunggu, dan kegagalannya
      // tidak boleh menggagalkan aksi utama.
      unawaited(
        LayananEmail.kirimKeEmail(
          penerima: penerima,
          judul: judul,
          isi: isi,
          tipe: tipe,
        ).catchError((e) {
          debugPrint('Gagal mengirim email: $e');
        }),
      );
    } catch (e) {
      debugPrint('Gagal mengirim notifikasi: $e');
    }
  }

  // Aliran notifikasi milik pengguna (terbaru di atas)
  static Stream<List<ModelNotifikasi>> alirkan(String uid, String peran) {
    final kunci = <String>[
      keUid(uid),
      kePeran(peran),
      keSemua,
      if (AppConstants.isPengurus(peran)) kePengurus,
    ];

    return _col.where('penerima', arrayContainsAny: kunci).snapshots().map((snap) {
      final list = snap.docs.map((doc) {
        final d = doc.data();
        final dibacaOleh = List<String>.from(d['dibacaOleh'] ?? const []);
        return ModelNotifikasi(
          id: doc.id,
          judul: d['judul'] ?? '',
          isi: d['isi'] ?? '',
          tipe: d['tipe'] ?? '',
          waktu: (d['createdAt'] as Timestamp?)?.toDate() ?? DateTime.now(),
          dibaca: dibacaOleh.contains(uid),
          refId: (d['refId'] ?? '').toString(),
        );
      }).toList();
      list.sort((a, b) => b.waktu.compareTo(a.waktu));
      return list;
    });
  }

  // Ambil id dokumen terbaru (berdasarkan createdAt) dari hasil query
  static String _idTerbaru(List<QueryDocumentSnapshot<Map<String, dynamic>>> docs) {
    if (docs.isEmpty) return '';
    final urut = List.of(docs);
    urut.sort((a, b) {
      final ta = (a.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
      final tb = (b.data()['createdAt'] as Timestamp?)?.toDate() ?? DateTime(2000);
      return tb.compareTo(ta);
    });
    return urut.first.id;
  }

  // Notifikasi lama belum menyimpan refId. Fungsi ini mencoba menemukan datanya
  // dari isi notifikasi (judul yang diapit tanda kutip, atau nama orang).
  // Mengembalikan '' kalau tidak ketemu.
  static Future<String> cariRefId(ModelNotifikasi n, String uid) async {
    try {
      final db = FirebaseFirestore.instance;
      final judulData = RegExp(r'"([^"]+)"').firstMatch(n.isi)?.group(1);

      if (n.tipe == 'kegiatan') {
        if (judulData == null) return '';
        final snap = await db.collection('kegiatan').where('judul', isEqualTo: judulData).get();
        if (snap.docs.isEmpty) return '';
        // Kalau ada beberapa judul yang sama, cocokkan dengan tanggal di isi notifikasi
        final bagian = n.isi.split(' • ');
        final tglIsi = bagian.length > 1 ? bagian[1].trim() : '';
        for (final d in snap.docs) {
          final t = DateTime.tryParse((d.data()['tanggal'] ?? '').toString());
          if (t != null && '${t.day}/${t.month}/${t.year}' == tglIsi) return d.id;
        }
        return snap.docs.first.id;
      }

      if (n.tipe == 'usulan') {
        if (judulData == null) return '';
        final snap = await db.collection('usulan').where('judul', isEqualTo: judulData).get();
        return _idTerbaru(snap.docs);
      }

      if (n.tipe == 'iuran') {
        if (n.judul == 'Tagihan iuran baru' || n.judul == 'Pembayaran iuran baru') {
          if (judulData == null) return '';
          final snap = await db.collection('iuran').where('judul', isEqualTo: judulData).get();
          final idIuran = _idTerbaru(snap.docs);
          if (n.judul == 'Tagihan iuran baru' || idIuran.isEmpty) return idIuran;

          // Pembayaran baru: cari pembayaran milik pengaju (namanya ada di isi notifikasi)
          final namaPengaju = n.isi.split(' mengajukan').first.trim();
          final snapBayar = await db.collection('pembayaran').where('iuranId', isEqualTo: idIuran).get();
          for (final d in snapBayar.docs) {
            if (d.data()['namaAnggota'] == namaPengaju) return d.id;
          }
          return '';
        }

        // Pembayaran dikonfirmasi / ditolak: pembayaran terbaru milik sendiri dengan status itu
        final status = n.judul.contains('dikonfirmasi') ? 'Lunas' : 'Ditolak';
        final snap = await db.collection('pembayaran').where('uidAnggota', isEqualTo: uid).get();
        return _idTerbaru(snap.docs.where((d) => d.data()['status'] == status).toList());
      }

      if (n.tipe == 'jabatan') return uid; // selalu ditujukan ke orangnya sendiri

      if (n.tipe == 'anggota') {
        if (n.judul == 'Akun Anda disetujui') return uid;
        // Pendaftaran baru: namanya ada di awal isi notifikasi
        final nama = n.isi.split(' mendaftar sebagai').first.split(' bergabung sebagai').first.trim();
        final snap = await db.collection('users').where('nama', isEqualTo: nama).get();
        return _idTerbaru(snap.docs);
      }
    } catch (e) {
      debugPrint('Gagal mencari data notifikasi lama: $e');
    }
    return '';
  }

  static Future<void> tandaiDibaca(String id, String uid) async {
    try {
      await _col.doc(id).update({
        'dibacaOleh': FieldValue.arrayUnion([uid]),
      });
    } catch (e) {
      debugPrint('Gagal menandai notifikasi dibaca: $e');
    }
  }

  static Future<void> tandaiSemuaDibaca(List<ModelNotifikasi> daftar, String uid) async {
    final belumDibaca = daftar.where((n) => !n.dibaca).toList();
    if (belumDibaca.isEmpty) return;
    try {
      final batch = FirebaseFirestore.instance.batch();
      for (final n in belumDibaca) {
        batch.update(_col.doc(n.id), {
          'dibacaOleh': FieldValue.arrayUnion([uid]),
        });
      }
      await batch.commit();
    } catch (e) {
      debugPrint('Gagal menandai semua notifikasi dibaca: $e');
    }
  }
}