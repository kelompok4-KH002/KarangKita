import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import '../core/theme/app_colors.dart';
import '../core/theme/app_text_styles.dart';
import '../core/widgets/app_header.dart';

/// Halaman Pengaturan untuk KarangKita.
/// Menampilkan informasi Akun (Hanya Baca), Keamanan (Reset Password), dan Tentang Aplikasi.
class HalamanPengaturan extends StatefulWidget {
  final String namaPengguna;
  final String peran;

  // Konstruktor HalamanPengaturan dengan parameter namaPengguna dan peran
  const HalamanPengaturan({
    super.key,
    required this.namaPengguna,
    required this.peran,
  });

  // Fungsi membuat state HalamanPengaturan
  @override
  State<HalamanPengaturan> createState() => _HalamanPengaturanState();
}

class _HalamanPengaturanState extends State<HalamanPengaturan> {
  // Status indikator proses pengiriman email reset kata sandi
  bool _sedangProsesReset = false;

  // Getter untuk mengambil alamat email pengguna yang sedang aktif dari FirebaseAuth
  String get _emailPengguna {
    final currentUser = FirebaseAuth.instance.currentUser;
    if (currentUser != null && currentUser.email != null && currentUser.email!.isNotEmpty) {
      return currentUser.email!;
    }
    return 'Belum diatur';
  }

  // Fungsi asinkron untuk Mengirim email reset kata sandi via FirebaseAuth.sendPasswordResetEmail
  Future<void> _prosesKirimResetPassword() async {
    final email = _emailPengguna;
    if (email == 'Belum diatur' || email.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Alamat email tidak ditemukan untuk akun ini.'),
          backgroundColor: AppColors.danger,
        ),
      );
      return;
    }

    setState(() {
      _sedangProsesReset = true;
    });

    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Email instruksi ubah kata sandi telah dikirim ke $email'),
          backgroundColor: AppColors.badgeGreenText,
        ),
      );
    } on FirebaseAuthException catch (e) {
      if (!mounted) return;
      String pesan = 'Gagal mengirim email reset kata sandi.';
      if (e.code == 'invalid-email') {
        pesan = 'Format email tidak valid.';
      } else if (e.code == 'user-not-found') {
        pesan = 'Pengguna dengan email ini tidak ditemukan.';
      } else if (e.message != null && e.message!.isNotEmpty) {
        pesan = e.message!;
      }
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(pesan),
          backgroundColor: AppColors.danger,
        ),
      );
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Terjadi kesalahan: ${e.toString()}'),
          backgroundColor: AppColors.danger,
        ),
      );
    } finally {
      if (mounted) {
        setState(() {
          _sedangProsesReset = false;
        });
      }
    }
  }

  // Fungsi untuk menampilkan AlertDialog konfirmasi reset kata sandi
  void _tampilkanDialogKonfirmasiReset() {
    final email = _emailPengguna;

    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.r16),
        title: const Row(
          children: [
            Icon(Icons.lock_reset, color: AppColors.primary),
            SizedBox(width: 8),
            Text('Ubah Kata Sandi', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 18)),
          ],
        ),
        content: Text(
          'Kirim email tautan untuk mengubah kata sandi ke $email?',
          style: const TextStyle(fontSize: 14, color: AppColors.textPrimary),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Batal', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.textWhite,
              shape: RoundedRectangleBorder(borderRadius: AppRadius.r8),
            ),
            onPressed: () {
              Navigator.pop(dialogContext);
              _prosesKirimResetPassword();
            },
            child: const Text('Kirim Email'),
          ),
        ],
      ),
    );
  }

  // Fungsi build utama untuk menyusun UI Halaman Pengaturan
  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: const AppHeader(
        title: 'Pengaturan',
        showBackButton: true,
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // BAGIAN 1: AKUN (HANYA BACA)
            const Text(
              'Informasi Akun',
              style: AppTextStyles.sectionTitle,
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.r16,
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Column(
                children: [
                  _buildItemAkun(
                    icon: Icons.person_outline,
                    label: 'Nama Lengkap',
                    value: widget.namaPengguna,
                  ),
                  const Divider(height: 1, color: AppColors.cardBorder),
                  _buildItemAkun(
                    icon: Icons.email_outlined,
                    label: 'Email',
                    value: _emailPengguna,
                  ),
                  const Divider(height: 1, color: AppColors.cardBorder),
                  _buildItemAkun(
                    icon: Icons.badge_outlined,
                    label: 'Jabatan / Peran',
                    value: widget.peran,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),

            // BAGIAN 2: KEAMANAN
            const Text(
              'Keamanan',
              style: AppTextStyles.sectionTitle,
            ),
            const SizedBox(height: 8),
            Container(
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.r16,
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: ListTile(
                leading: const ContainerBoxIcon(icon: Icons.lock_outline),
                title: const Text(
                  'Ubah kata sandi',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
                subtitle: const Text(
                  'Kirim email instruksi pemulihan kata sandi',
                  style: AppTextStyles.cardSubtitle,
                ),
                trailing: _sedangProsesReset
                    ? const SizedBox(
                        width: 20,
                        height: 20,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.arrow_forward_ios, size: 16, color: AppColors.textMuted),
                onTap: _sedangProsesReset ? null : _tampilkanDialogKonfirmasiReset,
              ),
            ),
            const SizedBox(height: 24),

            // BAGIAN 3: TENTANG APLIKASI
            const Text(
              'Tentang',
              style: AppTextStyles.sectionTitle,
            ),
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(16.0),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.r16,
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Column(
                children: [
                  Container(
                    width: 56,
                    height: 56,
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: AppRadius.r16,
                    ),
                    child: const Icon(
                      Icons.groups_outlined,
                      size: 32,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 12),
                  const Text(
                    'KarangKita',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Sistem Informasi & Manajemen Karang Taruna',
                    style: AppTextStyles.cardSubtitle,
                  ),
                  const SizedBox(height: 16),
                  const Divider(height: 1, color: AppColors.cardBorder),
                  const SizedBox(height: 16),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Pengembang',
                        style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                      ),
                      Text(
                        'Tugas Kelompok 4',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  const Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        'Versi Aplikasi',
                        style: TextStyle(fontSize: 13, color: AppColors.textSecondary),
                      ),
                      Text(
                        'v1.0.0',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // Helper widget fungsi untuk membuat item baris akun (Hanya Baca)
  Widget _buildItemAkun({
    required IconData icon,
    required String label,
    required String value,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Row(
        children: [
          ContainerBoxIcon(icon: icon),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(label, style: AppTextStyles.cardSubtitle),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
            decoration: BoxDecoration(
              color: AppColors.badgeNeutralBg,
              borderRadius: AppRadius.r6,
            ),
            child: const Text(
              'Hanya Baca',
              style: TextStyle(
                fontSize: 10,
                color: AppColors.badgeNeutralText,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Helper widget ikon dengan background transparan halus.
class ContainerBoxIcon extends StatelessWidget {
  final IconData icon;

  // Konstruktor ContainerBoxIcon
  const ContainerBoxIcon({super.key, required this.icon});

  // Fungsi build widget ContainerBoxIcon
  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.primaryLight,
        borderRadius: AppRadius.r8,
      ),
      child: Icon(icon, size: 20, color: AppColors.primary),
    );
  }
}
