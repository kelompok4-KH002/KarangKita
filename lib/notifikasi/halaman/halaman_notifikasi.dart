import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_text_styles.dart';
import '../../iuran/halaman/halaman_iuran.dart';
import '../../kegiatan/admin/halaman/halaman_detail_kegiatan.dart';
import '../../kegiatan/admin/komponen/komponen_kegiatan_admin.dart';
import '../layanan/layanan_notifikasi.dart';

// Halaman daftar notifikasi pengguna (keanggotaan & usulan kegiatan)
class HalamanNotifikasi extends StatelessWidget {
  final String uid;
  final String peran;
  final String nama;

  const HalamanNotifikasi({
    super.key,
    required this.uid,
    required this.peran,
    this.nama = 'Pengguna',
  });

  static const List<String> _bulan = [
    '', 'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
  ];

  static String _formatWaktu(DateTime t) {
    final selisih = DateTime.now().difference(t);
    if (selisih.inMinutes < 1) return 'Baru saja';
    if (selisih.inMinutes < 60) return '${selisih.inMinutes} menit lalu';
    if (selisih.inHours < 24) return '${selisih.inHours} jam lalu';
    final jam = t.hour.toString().padLeft(2, '0');
    final menit = t.minute.toString().padLeft(2, '0');
    return '${t.day} ${_bulan[t.month]} ${t.year}, $jam:$menit';
  }

  static IconData _ikon(String tipe) {
    switch (tipe) {
      case 'anggota':
        return Icons.person_add_alt_1_outlined;
      case 'jabatan':
        return Icons.badge_outlined;
      case 'usulan':
        return Icons.lightbulb_outline;
      case 'kegiatan':
      case 'iuran':
        return Icons.event_note_outlined;
      default:
        return Icons.notifications_none;
    }
  }

  // Buka detail kegiatan/jadwal. Detail ditumpuk di atas daftar notifikasi,
  // jadi tombol kembali mengantar pengguna ke daftar notifikasi lagi.
  Future<void> _bukaKegiatan(
      NavigatorState nav,
      ScaffoldMessengerState messenger,
      String id,
      ) async {
    try {
      final doc = await FirebaseFirestore.instance.collection('kegiatan').doc(id).get();
      final data = doc.data();
      if (!doc.exists || data == null) {
        messenger.showSnackBar(
          const SnackBar(content: Text('Kegiatan ini sudah tidak tersedia')),
        );
        return;
      }
      final k = ModelKegiatanAdmin(
        id: data['id'] ?? doc.id,
        judul: data['judul'] ?? '',
        tanggal: DateTime.tryParse(data['tanggal'] ?? '') ?? DateTime.now(),
        waktu: data['waktu'] ?? '07:30 WIB',
        lokasi: data['lokasi'] ?? '',
        kategori: data['kategori'] ?? 'Sosial',
        deskripsi: data['deskripsi'] ?? '',
        manualStatus: data['status'],
        lat: (data['lat'] as num?)?.toDouble(),
        lng: (data['lng'] as num?)?.toDouble(),
      );
      nav.push(MaterialPageRoute(builder: (_) => HalamanDetailKegiatan(kegiatan: k)));
    } catch (e) {
      messenger.showSnackBar(
        const SnackBar(content: Text('Gagal membuka kegiatan, periksa koneksi internet')),
      );
    }
  }

  // Pindah ke halaman/data yang dimaksud notifikasi
  Future<void> _bukaTujuan(BuildContext context, ModelNotifikasi n) async {
    final nav = Navigator.of(context);
    final messenger = ScaffoldMessenger.of(context);

    // Notifikasi lama belum punya refId -> cari datanya dari isi notifikasi
    final refId = n.refId.isNotEmpty ? n.refId : await LayananNotifikasi.cariRefId(n, uid);

    // Iuran: halaman tersendiri, dibuka langsung di tab/data yang dimaksud
    if (n.tipe == 'iuran') {
      final tujuan = n.judul == 'Tagihan iuran baru'
          ? 'tagihan'
          : n.judul == 'Pembayaran iuran baru'
          ? 'verifikasi'
          : 'riwayat';
      nav.push(MaterialPageRoute(
        builder: (_) => HalamanIuran(
          namaPengguna: nama,
          peran: peran,
          tujuan: tujuan,
          refId: refId,
        ),
      ));
      return;
    }

    // Kegiatan/jadwal baru: langsung ke detailnya
    if (n.tipe == 'kegiatan' && refId.isNotEmpty) {
      await _bukaKegiatan(nav, messenger, refId);
      return;
    }

    // Sisanya: pindah tab. Usulan & anggota sekaligus membuka datanya.
    final int? tab;
    switch (n.tipe) {
      case 'usulan':
        tab = 2;
        if (refId.isNotEmpty) NavigasiNotifikasi.usulanDibuka.value = refId;
        break;
      case 'kegiatan':
        tab = n.judul.toLowerCase().contains('rapat') ? 3 : 1; // data tidak ditemukan
        break;
      case 'anggota':
      case 'jabatan':
        tab = 4;
        if (refId.isNotEmpty) NavigasiNotifikasi.anggotaDibuka.value = refId;
        break;
      default:
        tab = null;
    }
    if (tab == null) return;

    nav.popUntil((route) => route.isFirst);
    NavigasiNotifikasi.tabTujuan.value = tab;
  }

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<List<ModelNotifikasi>>(
      stream: LayananNotifikasi.alirkan(uid, peran),
      builder: (context, snapshot) {
        final daftar = snapshot.data ?? const <ModelNotifikasi>[];
        final adaBelumDibaca = daftar.any((n) => !n.dibaca);

        return Scaffold(
          backgroundColor: AppColors.background,
          appBar: AppBar(
            title: const Text('Notifikasi', style: AppTextStyles.headerTitle),
            centerTitle: true,
            backgroundColor: AppColors.surface,
            foregroundColor: AppColors.textPrimary,
            elevation: 0.5,
            actions: [
              if (adaBelumDibaca)
                TextButton(
                  onPressed: () => LayananNotifikasi.tandaiSemuaDibaca(daftar, uid),
                  child: const Text('Tandai semua'),
                ),
            ],
          ),
          body: Builder(
            builder: (context) {
              if (snapshot.hasError) {
                return const Center(
                  child: Padding(
                    padding: EdgeInsets.all(24),
                    child: Text(
                      'Gagal memuat notifikasi. Periksa koneksi internet atau izin akses.',
                      textAlign: TextAlign.center,
                      style: AppTextStyles.statLabel,
                    ),
                  ),
                );
              }
              if (snapshot.connectionState == ConnectionState.waiting && !snapshot.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (daftar.isEmpty) {
                return const Center(
                  child: Text('Belum ada notifikasi', style: AppTextStyles.statLabel),
                );
              }
              return ListView.builder(
                padding: const EdgeInsets.all(16),
                itemCount: daftar.length,
                itemBuilder: (context, index) => _buildItem(context, daftar[index]),
              );
            },
          ),
        );
      },
    );
  }

  Widget _buildItem(BuildContext context, ModelNotifikasi n) {
    return GestureDetector(
      onTap: () {
        if (!n.dibaca) LayananNotifikasi.tandaiDibaca(n.id, uid);
        _bukaTujuan(context, n);
      },
      child: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: n.dibaca ? AppColors.surface : AppColors.primaryLight,
          borderRadius: AppRadius.r12,
          border: Border.all(color: AppColors.cardBorder),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: const BoxDecoration(color: AppColors.surface, shape: BoxShape.circle),
              child: Icon(_ikon(n.tipe), size: 20, color: AppColors.primary),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    n.judul,
                    style: AppTextStyles.cardTitle.copyWith(
                      fontWeight: n.dibaca ? FontWeight.w600 : FontWeight.bold,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(n.isi, style: AppTextStyles.cardSubtitle),
                  const SizedBox(height: 6),
                  Text(
                    _formatWaktu(n.waktu),
                    style: const TextStyle(fontSize: 11, color: AppColors.textMuted),
                  ),
                ],
              ),
            ),
            if (!n.dibaca)
              Container(
                margin: const EdgeInsets.only(left: 8, top: 4),
                width: 8,
                height: 8,
                decoration: const BoxDecoration(color: AppColors.danger, shape: BoxShape.circle),
              ),
          ],
        ),
      ),
    );
  }
}