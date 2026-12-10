import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_text_styles.dart';
import '../core/widgets/app_header.dart';

/// Halaman Bantuan & FAQ statis untuk aplikasi KarangKita.
class HalamanBantuanFaq extends StatelessWidget {
  // Konstruktor widget HalamanBantuanFaq
  const HalamanBantuanFaq({super.key});

  // Data statis pertanyaan dan jawaban FAQ Bahasa Indonesia
  static const List<Map<String, String>> _daftarFaq = [
    {
      'pertanyaan': 'Bagaimana cara mendaftar dan hadir di kegiatan?',
      'jawaban':
          'Buka menu Kegiatan pada aplikasi, pilih kegiatan yang ingin Anda ikuti, lalu klik tombol "Daftar / Hadir" untuk mencatatkan keikutsertaan Anda. Pastikan Anda hadir tepat waktu sesuai lokasi dan jadwal kegiatan.',
    },
    {
      'pertanyaan': 'Bagaimana cara absen kehadiran dengan kode pada hari H?',
      'jawaban':
          'Pada hari pelaksanaan kegiatan, pengurus atau panitia akan membagikan kode presensi. Buka detail kegiatan terkait di menu Kegiatan, lalu masukkan kode presensi tersebut untuk memverifikasi kehadiran Anda.',
    },
    {
      'pertanyaan': 'Bagaimana cara membayar iuran taruna?',
      'jawaban':
          'Buka menu Iuran Taruna pada drawer. Pilih periode iuran dan metode pembayaran:\n'
              '• Online via Midtrans: Pembayaran berhasil akan langsung mengubah status menjadi Lunas secara otomatis.\n'
              '• Tunai: Lakukan pembayaran secara langsung kepada Bendahara. Status akan diperbarui menjadi Lunas setelah diverifikasi oleh Bendahara.',
    },
    {
      'pertanyaan': 'Bagaimana cara mengusulkan kegiatan baru?',
      'jawaban':
          'Masuk ke menu Usulan Kegiatan melalui drawer atau navigasi bawah. Klik tombol "+ Usulkan Kegiatan", isi formulir judul, deskripsi, lokasi, estimasi biaya, dan tanggal usulan, lalu kirim. Pengurus KarangKita akan meninjau dan menindaklanjuti usulan Anda.',
    },
    {
      'pertanyaan': 'Bagaimana cara melihat jadwal kegiatan KarangKita?',
      'jawaban':
          'Buka menu Jadwal di navigasi aplikasi. Anda dapat melihat kalender kegiatan mingguan/bulanan serta daftar lengkap agenda kegiatan KarangKita yang akan datang.',
    },
    {
      'pertanyaan': 'Bagaimana jika saya lupa kata sandi?',
      'jawaban':
          'Anda dapat melakukan reset kata sandi melalui menu Pengaturan > Keamanan > Ubah kata sandi. Email tautan pemulihan akan dikirimkan ke email akun Anda. Jika belum masuk aplikasi, klik "Lupa kata sandi?" di halaman login.',
    },
  ];

  // Fungsi build utama untuk menyusun antarmuka Halaman Bantuan & FAQ
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const AppHeader(
        title: 'Bantuan & FAQ',
        showBackButton: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // Card Banner Informasi Bantuan
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16.0),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: AppRadius.r16,
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: const Row(
                children: [
                  CircleAvatar(
                    backgroundColor: AppColors.primary,
                    child: Icon(Icons.help_outline, color: AppColors.textWhite),
                  ),
                  SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Pusat Bantuan KarangKita',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primary,
                          ),
                        ),
                        SizedBox(height: 2),
                        Text(
                          'Temukan jawaban atas pertanyaan umum seputar penggunaan aplikasi KarangKita.',
                          style: AppTextStyles.cardSubtitle,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),

            const Text(
              'Pertanyaan Sering Diajukan (FAQ)',
              style: AppTextStyles.sectionTitle,
            ),
            const SizedBox(height: 12),

            // Daftar ExpansionTile FAQ
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: _daftarFaq.length,
              separatorBuilder: (context, index) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final faq = _daftarFaq[index];
                return Container(
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.r12,
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Theme(
                    data: Theme.of(context).copyWith(
                      dividerColor: Colors.transparent,
                    ),
                    child: ExpansionTile(
                      iconColor: AppColors.primary,
                      collapsedIconColor: AppColors.textSecondary,
                      tilePadding: const EdgeInsets.symmetric(
                        horizontal: 16.0,
                        vertical: 4.0,
                      ),
                      childrenPadding: const EdgeInsets.only(
                        left: 16.0,
                        right: 16.0,
                        bottom: 16.0,
                      ),
                      title: Text(
                        faq['pertanyaan'] ?? '',
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      children: [
                        Text(
                          faq['jawaban'] ?? '',
                          style: const TextStyle(
                            fontSize: 13,
                            color: AppColors.textSecondary,
                            height: 1.4,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }
}
