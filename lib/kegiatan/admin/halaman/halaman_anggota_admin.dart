import 'package:flutter/material.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_constants.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/category_chip.dart';
import '../../../autentikasi/layanan/pengalihan_role.dart';
import '../../../notifikasi/layanan/layanan_notifikasi.dart';

// Model Data Anggota Admin
class ModelAnggotaAdmin {
  final String id;
  final String nama;
  final String jabatan;
  final String whatsapp;
  final bool disetujui;

  ModelAnggotaAdmin({
    required this.id,
    required this.nama,
    required this.jabatan,
    required this.whatsapp,
    this.disetujui = true,
  });
}

// Halaman Kelola Anggota Admin
class HalamanAnggotaAdmin extends StatefulWidget {
  const HalamanAnggotaAdmin({super.key});

  @override
  State<HalamanAnggotaAdmin> createState() => _HalamanAnggotaAdminState();
}

class _HalamanAnggotaAdminState extends State<HalamanAnggotaAdmin> {
  final TextEditingController _searchController = TextEditingController();
  late List<ModelAnggotaAdmin> _daftarAnggota;
  bool _sedangMemuat = true;
  bool _adaErrorMemuat = false;
  String _pesanErrorMemuat = '';
  
  String _currentUserRole = 'Anggota';
  String _currentUserId = '';
  bool _sedangSinkron = false;

  @override
  void initState() {
    super.initState();
    _daftarAnggota = [];
    _muatUserFirestore();
    NavigasiNotifikasi.anggotaDibuka.addListener(_bukaAnggotaDariNotifikasi);
  }

  // Dari notifikasi: tampilkan anggota yang dimaksud.
  // Ketua yang menerima pendaftaran baru langsung dibuka dialog persetujuannya,
  // selain itu daftar disaring ke nama anggota tersebut.
  void _bukaAnggotaDariNotifikasi() {
    final uid = NavigasiNotifikasi.anggotaDibuka.value;
    if (uid == null || uid.isEmpty) return;
    if (_sedangMemuat) return; // dipanggil lagi otomatis setelah data selesai dimuat
    NavigasiNotifikasi.anggotaDibuka.value = null; // reset

    final idx = _daftarAnggota.indexWhere((a) => a.id == uid);
    if (idx == -1) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Anggota ini sudah tidak tersedia')),
      );
      return;
    }
    final item = _daftarAnggota[idx];
    if (_isKetuaOrAdmin && !item.disetujui) {
      _bukaModalForm(item);
    } else {
      setState(() => _searchController.text = item.nama);
    }
  }

  void _sinkronkanKontak() async {
    setState(() {
      _sedangSinkron = true;
    });

    try {
      final snap = await FirebaseFirestore.instance.collection('users').get();
      final db = FirebaseFirestore.instance;
      final batch = db.batch();
      int count = 0;

      for (var doc in snap.docs) {
        final data = doc.data();
        final rawUsername = (data['username'] ?? '').toString();
        final email = (data['email'] ?? (rawUsername.contains('@') ? rawUsername : (rawUsername.isNotEmpty ? '$rawUsername@karangkita.app' : ''))).toString();

        if (email.isNotEmpty) {
          final role = AppConstants.normalisasiPeran(data['role'] ?? data['jabatan']);
          final isDisetujui = data['disetujui'] ?? true;
          batch.set(
            db.collection('kontak').doc(doc.id),
            {
              'uid': doc.id,
              'nama': (data['nama'] ?? data['username'] ?? 'Pengguna').toString(),
              'email': email,
              'role': role,
              'disetujui': isDisetujui,
            },
            SetOptions(merge: true),
          );
          count++;
        }
      }

      await batch.commit();

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Berhasil menyinkronkan $count kontak ke koleksi kontak.')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_getPesanError(e)), backgroundColor: AppColors.danger),
      );
    } finally {
      if (mounted) {
        setState(() {
          _sedangSinkron = false;
        });
      }
    }
  }

  @override
  void dispose() {
    NavigasiNotifikasi.anggotaDibuka.removeListener(_bukaAnggotaDariNotifikasi);
    _searchController.dispose();
    super.dispose();
  }

  String _getPesanError(Object e) {
    if (e is FirebaseException && e.code == 'permission-denied') {
      return 'Anda tidak punya izin untuk tindakan ini';
    }
    return 'Gagal menyimpan, periksa koneksi internet';
  }

  String _getPesanErrorHapus(Object e) {
    if (e is FirebaseException && e.code == 'permission-denied') {
      return 'Anda tidak punya izin untuk tindakan ini';
    }
    return 'Gagal menghapus anggota, periksa koneksi internet';
  }

  // Muat data anggota & profil user yang sedang login dari Cloud Firestore
  void _muatUserFirestore() async {
    setState(() {
      _sedangMemuat = true;
      _adaErrorMemuat = false;
    });

    final uid = FirebaseAuth.instance.currentUser?.uid;
    if (uid != null) {
      _currentUserId = uid;
    }

    try {
      final snap = await FirebaseFirestore.instance.collection('users').get();
      final List<ModelAnggotaAdmin> cloudList = [];
      
      for (var doc in snap.docs) {
        final data = doc.data();
        final docId = doc.id;
        final userRole = AppConstants.normalisasiPeran(data['role']);
        
        if (docId == _currentUserId) {
          _currentUserRole = userRole;
        }

        cloudList.add(ModelAnggotaAdmin(
          id: docId,
          nama: data['nama'] ?? data['username'] ?? 'Pengguna',
          jabatan: userRole,
          whatsapp: data['whatsapp'] ?? '081234567890',
          disetujui: data['disetujui'] ?? true,
        ));
      }

      if (mounted) {
        setState(() {
          _daftarAnggota = cloudList;
          _sedangMemuat = false;
        });
        _bukaAnggotaDariNotifikasi();
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _sedangMemuat = false;
          _adaErrorMemuat = true;
          _pesanErrorMemuat = e is FirebaseException && e.code == 'permission-denied'
              ? 'Anda tidak punya izin untuk membaca data ini'
              : 'Gagal memuat data, periksa koneksi internet';
        });
      }
    }
  }

  bool get _isKetuaOrAdmin => AppConstants.bolehKelolaKeanggotaan(_currentUserRole);

  // Pemegang jabatan inti (Ketua/Sekretaris/Bendahara) selain [kecualiId], null jika kosong
  ModelAnggotaAdmin? _pemegangJabatan(String jabatan, {String? kecualiId}) {
    for (final a in _daftarAnggota) {
      if (a.jabatan == jabatan && a.id != kecualiId && a.disetujui) return a;
    }
    return null;
  }

  List<ModelAnggotaAdmin> _getFiltered() {
    final query = _searchController.text.toLowerCase().trim();
    if (query.isEmpty) return _daftarAnggota;
    return _daftarAnggota.where((item) {
      return item.nama.toLowerCase().contains(query) ||
          item.jabatan.toLowerCase().contains(query) ||
          item.whatsapp.contains(query);
    }).toList();
  }

  void _simpanAnggota(ModelAnggotaAdmin item, bool isEdit, Map<String, dynamic> updatePayload) async {
    try {
      if (!isEdit && updatePayload.containsKey('username') && updatePayload.containsKey('password')) {
        // Buat akun Auth + Firestore via LayananAutentikasi
        final res = await LayananAutentikasi.daftar(
          nama: item.nama,
          username: updatePayload['username'] ?? '',
          whatsapp: item.whatsapp,
          password: updatePayload['password'] ?? '123456',
          peranString: item.jabatan,
          pertahankanSesi: true,
        );

        if (!res.sukses) {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text(res.pesan), backgroundColor: AppColors.danger),
          );
          return;
        }

        // Tampilkan pesan sukses dengan kredensial baru
        if (!mounted) return;
        final u = updatePayload['username'];
        final p = updatePayload['password'];
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text('Akun "${item.nama}" berhasil dibuat!\nUsername: $u | Password: $p'),
            duration: const Duration(seconds: 5),
          ),
        );
        _muatUserFirestore();
        return;
      }

      // Validasi jabatan inti pada mode Edit (hanya Ketua yang boleh mengubah peran)
      String? jabatanLama;
      if (isEdit && _isKetuaOrAdmin) {
        for (final a in _daftarAnggota) {
          if (a.id == item.id) jabatanLama = a.jabatan;
        }
        final berubah = jabatanLama != null && jabatanLama != item.jabatan;

        // Ketua tidak boleh melepas jabatannya sendiri tanpa penerus
        if (berubah && item.id == _currentUserId && jabatanLama == 'Ketua') {
          if (!mounted) return;
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Untuk melepas jabatan Ketua, tetapkan anggota lain sebagai Ketua lewat tombol edit anggota tersebut.'),
              backgroundColor: AppColors.danger,
            ),
          );
          return;
        }

        if (berubah && AppConstants.kJabatanInti.contains(item.jabatan)) {
          final pemegang = _pemegangJabatan(item.jabatan, kecualiId: item.id);

          if (pemegang != null) {
            final serahTerimaKetua = item.jabatan == 'Ketua' && pemegang.id == _currentUserId;
            if (!serahTerimaKetua) {
              if (!mounted) return;
              ScaffoldMessenger.of(context).showSnackBar(
                SnackBar(
                  content: Text(
                    'Jabatan ${item.jabatan} sedang dijabat ${pemegang.nama}. Ubah jabatan ${pemegang.nama} terlebih dahulu.',
                  ),
                  backgroundColor: AppColors.danger,
                ),
              );
              return;
            }

            // Serah terima Ketua: Ketua sekarang turun menjadi Pengurus
            if (!mounted) return;
            final lanjut = await showDialog<bool>(
              context: context,
              builder: (context) => AlertDialog(
                shape: RoundedRectangleBorder(borderRadius: AppRadius.r16),
                title: const Text('Serahkan jabatan Ketua?', style: TextStyle(fontWeight: FontWeight.bold)),
                content: Text(
                  'Jabatan Ketua akan diberikan kepada ${item.nama}. Anda akan menjadi Pengurus dan tidak lagi bisa mengelola keanggotaan.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text('Batal', style: TextStyle(color: AppColors.textSecondary)),
                  ),
                  ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.textWhite,
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Serahkan'),
                  ),
                ],
              ),
            );
            if (lanjut != true) return;

            // Tulis keduanya sekaligus agar tidak ada kondisi dua Ketua / tanpa Ketua
            final db = FirebaseFirestore.instance;
            final batch = db.batch();
            batch.set(db.collection('users').doc(item.id), updatePayload, SetOptions(merge: true));
            batch.set(db.collection('users').doc(pemegang.id), {'role': 'Pengurus'}, SetOptions(merge: true));

            final Map<String, dynamic> kontakPayloadItem = {};
            if (updatePayload.containsKey('nama')) kontakPayloadItem['nama'] = updatePayload['nama'];
            if (updatePayload.containsKey('email')) kontakPayloadItem['email'] = updatePayload['email'];
            if (updatePayload.containsKey('role')) kontakPayloadItem['role'] = updatePayload['role'];
            if (updatePayload.containsKey('disetujui')) kontakPayloadItem['disetujui'] = updatePayload['disetujui'];
            if (kontakPayloadItem.isNotEmpty) {
              batch.set(db.collection('kontak').doc(item.id), kontakPayloadItem, SetOptions(merge: true));
            }
            batch.set(db.collection('kontak').doc(pemegang.id), {'role': 'Pengurus'}, SetOptions(merge: true));

            await batch.commit();

            await LayananNotifikasi.kirim(
              penerima: [LayananNotifikasi.keUid(item.id)],
              judul: 'Anda ditetapkan sebagai Ketua',
              isi: '${pemegang.nama} menyerahkan jabatan Ketua kepada Anda.',
              tipe: 'jabatan',
              refId: item.id,
            );
            await LayananNotifikasi.kirim(
              penerima: [LayananNotifikasi.keUid(pemegang.id)],
              judul: 'Jabatan Anda berubah',
              isi: 'Anda kini menjabat sebagai Pengurus.',
              tipe: 'jabatan',
              refId: pemegang.id,
            );

            if (!mounted) return;
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(content: Text('Jabatan Ketua diserahkan kepada ${item.nama}')),
            );
            _muatUserFirestore();
            return;
          }
        }
      }

      // 1. Tulis ke Firestore DULU (users & kontak untuk mode Edit)
      final db = FirebaseFirestore.instance;
      final batch = db.batch();
      batch.set(db.collection('users').doc(item.id), updatePayload, SetOptions(merge: true));

      final Map<String, dynamic> kontakPayload = {};
      if (updatePayload.containsKey('nama')) kontakPayload['nama'] = updatePayload['nama'];
      if (updatePayload.containsKey('email')) kontakPayload['email'] = updatePayload['email'];
      if (updatePayload.containsKey('role')) kontakPayload['role'] = updatePayload['role'];
      if (updatePayload.containsKey('disetujui')) kontakPayload['disetujui'] = updatePayload['disetujui'];
      if (kontakPayload.isNotEmpty) {
        batch.set(db.collection('kontak').doc(item.id), kontakPayload, SetOptions(merge: true));
      }
      await batch.commit();

      // Notifikasi keanggotaan jika jabatan berubah
      if (isEdit && jabatanLama != null && jabatanLama != item.jabatan) {
        await LayananNotifikasi.kirim(
          penerima: [LayananNotifikasi.keUid(item.id)],
          judul: 'Jabatan Anda berubah',
          isi: 'Jabatan Anda kini: ${item.jabatan}.',
          tipe: 'jabatan',
          refId: item.id,
        );
      }

      // 2. Jika Firestore BERHASIL, perbarui list lokal
      final currentList = List<ModelAnggotaAdmin>.from(_daftarAnggota);
      if (isEdit) {
        final idx = currentList.indexWhere((a) => a.id == item.id);
        if (idx != -1) currentList[idx] = item;
      } else {
        currentList.insert(0, item);
      }

      setState(() {
        _daftarAnggota = currentList;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(isEdit ? 'Data anggota berhasil diperbarui' : 'Anggota baru berhasil ditambahkan')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_getPesanError(e)), backgroundColor: AppColors.danger),
      );
    }
  }

  void _setujuiAkun(ModelAnggotaAdmin item) async {
    try {
      final db = FirebaseFirestore.instance;
      final batch = db.batch();
      batch.update(db.collection('users').doc(item.id), {'disetujui': true});
      batch.set(db.collection('kontak').doc(item.id), {'disetujui': true}, SetOptions(merge: true));
      await batch.commit();

      await LayananNotifikasi.kirim(
        penerima: [LayananNotifikasi.keUid(item.id)],
        judul: 'Akun Anda disetujui',
        isi: 'Pendaftaran Anda sebagai ${item.jabatan} telah disetujui. Silakan masuk ke aplikasi.',
        tipe: 'anggota',
        refId: item.id,
      );

      final updated = ModelAnggotaAdmin(
        id: item.id,
        nama: item.nama,
        jabatan: item.jabatan,
        whatsapp: item.whatsapp,
        disetujui: true,
      );

      final currentList = List<ModelAnggotaAdmin>.from(_daftarAnggota);
      final idx = currentList.indexWhere((a) => a.id == item.id);
      if (idx != -1) currentList[idx] = updated;

      setState(() {
        _daftarAnggota = currentList;
      });

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Akun Pengurus ${item.nama} berhasil disetujui (ACC)!')),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(_getPesanError(e)), backgroundColor: AppColors.danger),
      );
    }
  }

  void _hapusAnggota(ModelAnggotaAdmin item) {
    // Proteksi: Mencegah Admin/Ketua/Pengurus menghapus akunnya sendiri
    if (item.id == _currentUserId) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Anda tidak dapat menghapus akun Anda sendiri!'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.r16),
        title: const Text('Hapus anggota?', style: TextStyle(fontWeight: FontWeight.bold)),
        content: Text('Apakah Anda yakin ingin menghapus "${item.nama}" dari daftar anggota? Tindakan ini tidak dapat dibatalkan.'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal', style: AppTextStyles.cardSubtitle),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.danger,
              foregroundColor: AppColors.textWhite,
              shape: RoundedRectangleBorder(borderRadius: AppRadius.r8),
            ),
            onPressed: () async {
              Navigator.pop(context); // Tutup dialog konfirmasi

              try {
                // 1. Hapus di Firestore DULU (users & kontak)
                final db = FirebaseFirestore.instance;
                final batch = db.batch();
                batch.delete(db.collection('users').doc(item.id));
                batch.delete(db.collection('kontak').doc(item.id));
                await batch.commit();

                // 2. Jika Firestore BERHASIL, hapus dari list lokal
                setState(() {
                  _daftarAnggota.removeWhere((a) => a.id == item.id);
                });

                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Anggota ${item.nama} berhasil dihapus')),
                );
              } catch (e) {
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text(_getPesanErrorHapus(e)), backgroundColor: AppColors.danger),
                );
              }
            },
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
  }

  void _bukaModalForm([ModelAnggotaAdmin? editItem]) {
    showDialog(
      context: context,
      builder: (context) => DialogTambahEditAnggota(
        anggotaEdit: editItem,
        isKetuaOrAdmin: _isKetuaOrAdmin,
        onSimpan: (newItem, payload) => _simpanAnggota(newItem, editItem != null, payload),
        onSetujui: editItem != null && !editItem.disetujui && _isKetuaOrAdmin ? () => _setujuiAkun(editItem) : null,
        onHapus: editItem != null ? () => _hapusAnggota(editItem) : null,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_sedangMemuat) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    if (_adaErrorMemuat) {
      return Scaffold(
        body: Center(
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Text(_pesanErrorMemuat, style: AppTextStyles.statLabel),
              const SizedBox(height: 12),
              ElevatedButton.icon(
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary, foregroundColor: AppColors.textWhite),
                onPressed: _muatUserFirestore,
                icon: const Icon(Icons.refresh, size: 18),
                label: const Text('Coba lagi'),
              ),
            ],
          ),
        ),
      );
    }

    final listFiltered = _getFiltered();
    final bool isPengurusUser = AppConstants.isPengurus(_currentUserRole);

    return Scaffold(
      body: Column(
        children: [
          // Search Bar
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
            child: TextField(
              controller: _searchController,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                hintText: 'Cari anggota...',
                hintStyle: AppTextStyles.inputHint,
                prefixIcon: const Icon(Icons.search, color: AppColors.primary, size: 20),
                contentPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                filled: true,
                fillColor: AppColors.surface,
                border: OutlineInputBorder(
                  borderRadius: AppRadius.r30,
                  borderSide: const BorderSide(color: AppColors.cardBorder),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: AppRadius.r30,
                  borderSide: const BorderSide(color: AppColors.cardBorder),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: AppRadius.r30,
                  borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
                ),
              ),
            ),
          ),

          if (_currentUserRole == 'Ketua') ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16.0),
              child: Align(
                alignment: Alignment.centerRight,
                child: OutlinedButton.icon(
                  onPressed: _sedangSinkron ? null : _sinkronkanKontak,
                  style: OutlinedButton.styleFrom(
                    foregroundColor: AppColors.primary,
                    side: const BorderSide(color: AppColors.primary),
                    shape: RoundedRectangleBorder(borderRadius: AppRadius.r20),
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                  ),
                  icon: _sedangSinkron
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2, color: AppColors.primary),
                        )
                      : const Icon(Icons.sync, size: 16),
                  label: const Text('Sinkronkan kontak', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                ),
              ),
            ),
            const SizedBox(height: 8),
          ],

          // List Items atau Empty States
          Expanded(
            child: _daftarAnggota.isEmpty
                ? const Center(
                    child: Text(
                      'Belum ada anggota terdaftar',
                      style: AppTextStyles.statLabel,
                    ),
                  )
                : listFiltered.isEmpty
                    ? const Center(
                        child: Text(
                          'Anggota tidak ditemukan',
                          style: AppTextStyles.statLabel,
                        ),
                      )
                    : ListView(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 4.0),
                        children: [
                          if (_searchController.text.trim().isEmpty) _buildStrukturPengurus(),
                          ...listFiltered.map(_buildMemberCard),
                        ],
                      ),
          ),
        ],
      ),
      floatingActionButton: isPengurusUser
          ? FloatingActionButton(
              onPressed: () => _bukaModalForm(),
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.textWhite,
              child: const Icon(Icons.add),
            )
          : null,
    );
  }

  // Kartu struktur pengurus inti: Ketua, Sekretaris, Bendahara
  Widget _buildStrukturPengurus() {
    const ikon = {
      'Ketua': Icons.workspace_premium_outlined,
      'Sekretaris': Icons.edit_note_outlined,
      'Bendahara': Icons.account_balance_wallet_outlined,
    };

    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.r16,
        border: Border.all(color: AppColors.cardBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Struktur Pengurus', style: AppTextStyles.sectionTitle),
          const SizedBox(height: 10),
          ...AppConstants.kJabatanInti.map((jabatan) {
            final pemegang = _pemegangJabatan(jabatan);
            return Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: InkWell(
                borderRadius: AppRadius.r10,
                onTap: (pemegang != null && AppConstants.isPengurus(_currentUserRole)) ? () => _bukaModalForm(pemegang) : null,
                child: Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: AppRadius.r10,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: const BoxDecoration(
                          color: AppColors.primaryLight,
                          shape: BoxShape.circle,
                        ),
                        child: Icon(ikon[jabatan], size: 18, color: AppColors.primary),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(jabatan, style: AppTextStyles.cardSubtitle),
                            const SizedBox(height: 2),
                            Text(
                              pemegang?.nama ?? 'Belum ditetapkan',
                              style: pemegang != null
                                  ? AppTextStyles.cardTitle
                                  : AppTextStyles.cardSubtitle.copyWith(fontStyle: FontStyle.italic),
                            ),
                          ],
                        ),
                      ),
                      if (pemegang != null)
                        Text(pemegang.whatsapp, style: AppTextStyles.cardSubtitle),
                    ],
                  ),
                ),
              ),
            );
          }),
          const SizedBox(height: 4),
          Text(
            _isKetuaOrAdmin
                ? 'Ketua dapat menetapkan jabatan lewat tombol edit pada daftar anggota.'
                : 'Jabatan inti ditetapkan oleh Ketua.',
            style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
          ),
        ],
      ),
    );
  }

  Widget _buildMemberCard(ModelAnggotaAdmin item) {
    final bool isPengurusUser = AppConstants.isPengurus(_currentUserRole);
    // Tombol Hapus X hanya tampil jika diperbolehkan:
    // - Ketua/Admin: untuk semua akun selain dirinya
    // - Pengurus (Sekretaris/Bendahara/Pengurus): hanya untuk akun Anggota
    final bool bolehHapus = isPengurusUser &&
        item.id != _currentUserId &&
        (_isKetuaOrAdmin || item.jabatan == 'Anggota');

    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: AppRadius.r16,
        border: Border.all(color: AppColors.cardBorder),
        boxShadow: const [
          BoxShadow(
            color: AppColors.cardShadow,
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        children: [
          // Avatar Lingkaran Inisial
          CircleAvatar(
            radius: 22,
            backgroundColor: AppColors.primaryLight,
            child: Text(
              item.nama.isNotEmpty ? item.nama[0].toUpperCase() : 'A',
              style: const TextStyle(
                fontWeight: FontWeight.bold,
                color: AppColors.primary,
              ),
            ),
          ),
          const SizedBox(width: 12),

          // Detail Member
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.nama,
                  style: AppTextStyles.cardTitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    CategoryChip(
                      kategori: item.disetujui ? item.jabatan : 'Menunggu persetujuan',
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '• ${item.whatsapp}',
                      style: AppTextStyles.cardSubtitle,
                    ),
                  ],
                ),
              ],
            ),
          ),

          // Action Buttons: Edit (Pensil) & Hapus (X)
          if (isPengurusUser) ...[
            IconButton(
              icon: const Icon(Icons.edit_outlined, size: 20, color: AppColors.primary),
              onPressed: () => _bukaModalForm(item),
            ),
            if (bolehHapus)
              IconButton(
                icon: const Icon(Icons.close_rounded, size: 20, color: AppColors.primary),
                onPressed: () => _hapusAnggota(item),
              ),
          ],
        ],
      ),
    );
  }
}

// Dialog Form Tambah / Edit Anggota
class DialogTambahEditAnggota extends StatefulWidget {
  final ModelAnggotaAdmin? anggotaEdit;
  final bool isKetuaOrAdmin;
  final Function(ModelAnggotaAdmin, Map<String, dynamic>) onSimpan;
  final VoidCallback? onSetujui;
  final VoidCallback? onHapus;

  const DialogTambahEditAnggota({
    super.key,
    this.anggotaEdit,
    required this.isKetuaOrAdmin,
    required this.onSimpan,
    this.onSetujui,
    this.onHapus,
  });

  @override
  State<DialogTambahEditAnggota> createState() => _DialogTambahEditAnggotaState();
}

class _DialogTambahEditAnggotaState extends State<DialogTambahEditAnggota> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _namaController;
  late TextEditingController _whatsappController;
  late TextEditingController _usernameController;
  late TextEditingController _passwordController;
  late String _peranTerpilih;
  bool _prosesSimpan = false;

  @override
  void initState() {
    super.initState();
    final edit = widget.anggotaEdit;
    _namaController = TextEditingController(text: edit?.nama ?? '');
    _whatsappController = TextEditingController(text: edit?.whatsapp ?? '');
    _usernameController = TextEditingController();
    _passwordController = TextEditingController(text: '123456');

    // Pertahankan peran awal anggota persis apa adanya saat edit
    final peranAwal = edit?.jabatan ?? 'Anggota';
    _peranTerpilih = AppConstants.kDaftarPeranUtama.contains(peranAwal) ? peranAwal : 'Anggota';
  }

  @override
  void dispose() {
    _namaController.dispose();
    _whatsappController.dispose();
    _usernameController.dispose();
    _passwordController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.anggotaEdit != null;
    final isPendingAcc = editPendingAcc(widget.anggotaEdit);

    // Opsi Dropdown Peran:
    // - Mode TAMBAH: hanya 'Anggota' (jabatan ditetapkan Ketua lewat Edit setelah akun dibuat)
    // - Mode EDIT (oleh Ketua/Admin): Pilihan lengkap (Ketua, Sekretaris, Bendahara, Pengurus, Anggota)
    final List<String> daftarPilihanPeran = !isEdit
        ? ['Anggota']
        : widget.isKetuaOrAdmin
            ? AppConstants.kDaftarPeranUtama
            : [_peranTerpilih];

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: AppRadius.r20),
      backgroundColor: AppColors.background,
      insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
      child: Container(
        width: double.infinity,
        padding: const EdgeInsets.all(20),
        child: SingleChildScrollView(
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Bar
                Row(
                  children: [
                    InkWell(
                      onTap: () => Navigator.pop(context),
                      child: const Icon(Icons.arrow_back, color: AppColors.textPrimary, size: 22),
                    ),
                    const SizedBox(width: 12),
                    Text(
                      isEdit ? 'Edit Data Anggota' : 'Tambah Anggota Baru',
                      style: AppTextStyles.formTitle,
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Card Container Form
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.r16,
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // Info Banner untuk Tambah Baru
                      if (!isEdit) ...[
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: AppRadius.r10,
                          ),
                          child: const Row(
                            children: [
                              Icon(Icons.info_outline, size: 18, color: AppColors.primary),
                              SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Akun login akan otomatis dibuatkan dan langsung aktif untuk login.',
                                  style: TextStyle(fontSize: 11, color: AppColors.primary),
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Nama Lengkap
                      _buildInputLabel('Nama Lengkap'),
                      TextFormField(
                        controller: _namaController,
                        decoration: _buildInputDecoration(
                          hintText: 'Nama lengkap anggota',
                          prefixIcon: Icons.person_outline,
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Nama lengkap wajib diisi';
                          }
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),

                      // Username & Password (Hanya untuk Tambah Baru)
                      if (!isEdit) ...[
                        _buildInputLabel('Username Login'),
                        TextFormField(
                          controller: _usernameController,
                          decoration: _buildInputDecoration(
                            hintText: 'Contoh: budi123',
                            prefixIcon: Icons.account_circle_outlined,
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Username login wajib diisi';
                            }
                            if (val.trim().contains(' ')) {
                              return 'Username tidak boleh mengandung spasi';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),

                        _buildInputLabel('Password Login'),
                        TextFormField(
                          controller: _passwordController,
                          obscureText: true,
                          decoration: _buildInputDecoration(
                            hintText: 'Min. 6 Karakter (Default: 123456)',
                            prefixIcon: Icons.lock_outline,
                          ),
                          validator: (val) {
                            if (val == null || val.trim().isEmpty) {
                              return 'Password wajib diisi';
                            }
                            if (val.trim().length < 6) {
                              return 'Password minimal 6 karakter';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 14),
                      ],

                      // Peran / Jabatan
                      _buildInputLabel('Peran / Jabatan'),
                      if (isEdit && !widget.isKetuaOrAdmin)
                        // Pengurus melihat peran sebagai teks read-only
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                          decoration: BoxDecoration(
                            color: AppColors.background,
                            borderRadius: AppRadius.r10,
                            border: Border.all(color: AppColors.cardBorder),
                          ),
                          child: Text(
                            _peranTerpilih,
                            style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.textSecondary),
                          ),
                        )
                      else
                        DropdownButtonFormField<String>(
                          value: _peranTerpilih,
                          decoration: _buildInputDecoration(hintText: 'Pilih Peran'),
                          items: daftarPilihanPeran
                              .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                              .toList(),
                          onChanged: (val) {
                            if (val != null) setState(() => _peranTerpilih = val);
                          },
                        ),
                      const SizedBox(height: 14),

                      // Nomor WhatsApp
                      _buildInputLabel('Nomor WhatsApp'),
                      TextFormField(
                        controller: _whatsappController,
                        keyboardType: TextInputType.phone,
                        decoration: _buildInputDecoration(
                          hintText: '081234567890',
                          prefixIcon: Icons.phone_outlined,
                        ),
                        validator: (val) {
                          if (val == null || val.trim().isEmpty) {
                            return 'Nomor WhatsApp wajib diisi';
                          }
                          final clean = val.trim();
                          if (!RegExp(r'^[0-9]+$').hasMatch(clean)) {
                            return 'Nomor WhatsApp hanya boleh berupa angka';
                          }
                          if (clean.length < 10 || clean.length > 14) {
                            return 'Nomor WhatsApp harus berpanjang 10-14 digit';
                          }
                          return null;
                        },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),

                // Tombol ACC Khusus (Opsi A) jika status disetujui == false (Hanya untuk Ketua/Admin)
                if (isPendingAcc && widget.isKetuaOrAdmin && widget.onSetujui != null) ...[
                  SizedBox(
                    width: double.infinity,
                    height: 44,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.badgeOrangeText,
                        foregroundColor: AppColors.textWhite,
                        shape: RoundedRectangleBorder(borderRadius: AppRadius.r12),
                      ),
                      onPressed: () {
                        Navigator.pop(context);
                        widget.onSetujui!();
                      },
                      child: const Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(Icons.check_circle_outline, size: 18),
                          SizedBox(width: 8),
                          Text('Setujui Akun Pengurus (ACC)', style: TextStyle(fontWeight: FontWeight.bold)),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                ],

                // Button Primary: Simpan
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: ElevatedButton(
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.textWhite,
                      shape: RoundedRectangleBorder(borderRadius: AppRadius.r12),
                      elevation: 0,
                    ),
                    onPressed: _prosesSimpan
                        ? null
                        : () async {
                            if (_formKey.currentState!.validate()) {
                              setState(() => _prosesSimpan = true);
                              final editItem = widget.anggotaEdit;
                              final namaNew = _namaController.text.trim();
                              final waNew = _whatsappController.text.trim();

                              // Konstruksi Payload Presisi:
                              final Map<String, dynamic> updatePayload = {
                                'nama': namaNew,
                                'whatsapp': waNew,
                              };

                              if (!isEdit) {
                                updatePayload['uid'] = DateTime.now().millisecondsSinceEpoch.toString();
                                updatePayload['role'] = _peranTerpilih;
                                updatePayload['disetujui'] = true;
                                updatePayload['username'] = _usernameController.text.trim().toLowerCase();
                                updatePayload['password'] = _passwordController.text.trim();
                              } else if (widget.isKetuaOrAdmin) {
                                // Ketua/Admin yang mengubah peran
                                updatePayload['role'] = _peranTerpilih;
                                updatePayload['disetujui'] = editItem?.disetujui ?? true;
                              }

                              final hasil = ModelAnggotaAdmin(
                                id: editItem?.id ?? updatePayload['uid'],
                                nama: namaNew,
                                jabatan: isEdit ? (widget.isKetuaOrAdmin ? _peranTerpilih : editItem!.jabatan) : _peranTerpilih,
                                whatsapp: waNew,
                                disetujui: editItem?.disetujui ?? true,
                              );

                              widget.onSimpan(hasil, updatePayload);
                              if (mounted) Navigator.pop(context);
                            }
                          },
                    child: _prosesSimpan
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(color: AppColors.textWhite, strokeWidth: 2),
                          )
                        : const Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(Icons.save_outlined, size: 18),
                              SizedBox(width: 8),
                              Text('Simpan', style: AppTextStyles.buttonPrimary),
                            ],
                          ),
                  ),
                ),
                const SizedBox(height: 10),

                // Button Outlined: Batal
                SizedBox(
                  width: double.infinity,
                  height: 48,
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.cardBorder),
                      shape: RoundedRectangleBorder(borderRadius: AppRadius.r12),
                    ),
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Batal', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
                const SizedBox(height: 16),

                // Red Link: Hapus Anggota (if editing)
                if (isEdit && widget.onHapus != null)
                  Center(
                    child: GestureDetector(
                      onTap: () {
                        Navigator.pop(context);
                        widget.onHapus!();
                      },
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(Icons.delete_outline, size: 18, color: AppColors.danger),
                          SizedBox(width: 6),
                          Text('Hapus Anggota', style: AppTextStyles.linkDanger),
                        ],
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  static bool editPendingAcc(ModelAnggotaAdmin? item) {
    return item != null && !item.disetujui;
  }

  static Widget _buildInputLabel(String label) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 6.0),
      child: Text(label, style: AppTextStyles.inputLabel),
    );
  }

  static InputDecoration _buildInputDecoration({
    required String hintText,
    IconData? prefixIcon,
  }) {
    return InputDecoration(
      hintText: hintText,
      hintStyle: AppTextStyles.inputHint,
      prefixIcon: prefixIcon != null ? Icon(prefixIcon, color: AppColors.primary, size: 18) : null,
      filled: true,
      fillColor: AppColors.background,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      border: OutlineInputBorder(
        borderRadius: AppRadius.r10,
        borderSide: const BorderSide(color: AppColors.cardBorder),
      ),
      enabledBorder: OutlineInputBorder(
        borderRadius: AppRadius.r10,
        borderSide: const BorderSide(color: AppColors.cardBorder),
      ),
      focusedBorder: OutlineInputBorder(
        borderRadius: AppRadius.r10,
        borderSide: const BorderSide(color: AppColors.primary, width: 1.5),
      ),
    );
  }
}
