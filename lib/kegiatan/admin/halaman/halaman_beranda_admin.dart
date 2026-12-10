import 'dart:async';
import 'package:flutter/material.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:cloud_firestore/cloud_firestore.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_constants.dart';
import '../../../core/theme/app_text_styles.dart';
import '../../../core/widgets/app_header.dart';
import '../../../core/widgets/app_drawer.dart';
import '../../../core/widgets/app_bottom_nav.dart';
import '../../../core/widgets/hero_card.dart';
import '../../../core/widgets/stat_card.dart';
import '../../../core/widgets/event_card.dart';
import '../../../autentikasi/layanan/layanan_email_akun.dart';
import '../../anggota/halaman/galeri_pages.dart';
import '../../anggota/halaman/kegiatan_pages.dart';
import '../komponen/komponen_kegiatan_admin.dart';
import 'halaman_kegiatan_admin.dart';
import '../../../jadwal/admin/halaman/halaman_jadwal_admin.dart';
import 'halaman_anggota_admin.dart';
import 'halaman_galeri_admin.dart';
import '../../../usulan/halaman/halaman_usulan.dart';
import '../../../pengurus/halaman/halaman_panel_pengurus.dart';
import '../../../notifikasi/layanan/layanan_notifikasi.dart';

// Container Utama Admin dengan BottomNavigationBar & Navigation Drawer
class HalamanBerandaAdmin extends StatefulWidget {
  final String namaPengguna;
  final String peran;

  const HalamanBerandaAdmin({
    super.key,
    this.namaPengguna = 'Admin KarangKita',
    this.peran = 'Ketua Pengurus',
  });

  @override
  State<HalamanBerandaAdmin> createState() => _HalamanBerandaAdminState();
}

class _HalamanBerandaAdminState extends State<HalamanBerandaAdmin> {
  int _currentIndex = 0;
  String _namaPenggunaReal = '';
  String _peranReal = '';
  bool _peranSiap = false;

  @override
  void initState() {
    super.initState();
    _namaPenggunaReal = widget.namaPengguna;
    _peranReal = widget.peran;
    _muatProfilUserRealtime();
    NavigasiNotifikasi.tabTujuan.addListener(_pindahTabDariNotifikasi);
  }

  @override
  void dispose() {
    NavigasiNotifikasi.tabTujuan.removeListener(_pindahTabDariNotifikasi);
    super.dispose();
  }

  // Dipanggil saat notifikasi dipencet: pindah ke tab yang dituju
  void _pindahTabDariNotifikasi() {
    final tab = NavigasiNotifikasi.tabTujuan.value;
    if (tab == null) return;
    NavigasiNotifikasi.tabTujuan.value = null; // reset supaya bisa dipakai lagi
    if (mounted) setState(() => _currentIndex = tab);
  }

  // Muat data profil user yang sedang login murni secara real-time dari Cloud Firestore
  void _muatProfilUserRealtime() async {
    try {
      final uid = FirebaseAuth.instance.currentUser?.uid;
      if (uid != null) {
        final doc = await FirebaseFirestore.instance.collection('users').doc(uid).get();
        if (doc.exists && doc.data() != null) {
          final data = doc.data()!;
          final namaCloud = data['nama'] ?? '';
          final roleCloud = data['role'] ?? data['jabatan'] ?? '';

          if (mounted) {
            setState(() {
              if (namaCloud.toString().trim().isNotEmpty) {
                _namaPenggunaReal = namaCloud.toString().trim();
              }
              if (roleCloud.toString().trim().isNotEmpty) {
                _peranReal = AppConstants.normalisasiPeran(roleCloud);
              }
            });
          }
        }
      }
      LayananEmailAkun.sinkronkanEmail();
    } catch (e) {
      // Biarkan mengunakan nilai fallback jika gagal
    } finally {
      if (mounted) {
        setState(() {
          _peranSiap = true;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final bool isAnggota = !AppConstants.isPengurus(_peranReal);

    void onGoToEliz(int elizIdx) {
      const elizMap = {0: 0, 1: 1, 2: 3, 3: 5};
      setState(() {
        _currentIndex = elizMap[elizIdx] ?? elizIdx;
      });
    }

    final List<Widget> pages = !_peranSiap
        ? []
        : isAnggota
            ? [
                BerandaPage(onGoTo: onGoToEliz),
                KegiatanPage(onGoTo: onGoToEliz),
                HalamanUsulan(namaPengguna: _namaPenggunaReal, peran: _peranReal),
                const JadwalPage(),
                const HalamanAnggotaAdmin(),
                const GaleriPage(),
              ]
            : [
                _BerandaTabContent(
                  namaPengguna: _namaPenggunaReal,
                  peran: _peranReal,
                  onPindahTab: (idx) {
                    setState(() {
                      _currentIndex = idx;
                    });
                  },
                ),
                const HalamanKegiatanAdmin(),
                HalamanUsulan(namaPengguna: _namaPenggunaReal, peran: _peranReal),
                const HalamanJadwalAdmin(),
                const HalamanAnggotaAdmin(),
                const HalamanGaleriAdmin(),
              ];

    return Scaffold(
      appBar: const AppHeader(title: 'KarangKita'),
      drawer: AppDrawer(
        activeIndex: _currentIndex,
        namaPengguna: _namaPenggunaReal,
        peran: _peranReal,
        onSelectTab: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
      ),
      body: !_peranSiap ? const Center(child: CircularProgressIndicator()) : pages[_currentIndex],
      bottomNavigationBar: AppBottomNav(
        currentIndex: _currentIndex,
        onTap: (index) {
          setState(() {
            _currentIndex = index;
          });
        },
      ),
    );
  }
}

// Widget Tab 1: Beranda Content (Dinamis Terhubung ke Cloud Firestore)
class _BerandaTabContent extends StatefulWidget {
  final String namaPengguna;
  final String peran;
  final Function(int) onPindahTab;

  const _BerandaTabContent({
    required this.namaPengguna,
    required this.peran,
    required this.onPindahTab,
  });

  @override
  State<_BerandaTabContent> createState() => _BerandaTabContentState();
}

class _BerandaTabContentState extends State<_BerandaTabContent> {
  int _jumlahKegiatan = 0;
  int _jumlahAnggota = 0;
  int _jumlahFoto = 0;
  List<ModelKegiatanAdmin> _kegiatanTerdekat = [];
  StreamSubscription? _subKegiatan;
  StreamSubscription? _subAnggota;
  StreamSubscription? _subGaleri;

  // Inisialisasi state dan mulai berlangganan data realtime Firestore
  @override
  void initState() {
    super.initState();
    _langgananDataRealtime();
  }

  // Membersihkan langganan stream saat widget di-dispose
  @override
  void dispose() {
    _subKegiatan?.cancel();
    _subAnggota?.cancel();
    _subGaleri?.cancel();
    super.dispose();
  }

  // Menyiapkan langganan stream realtime ke Cloud Firestore
  void _langgananDataRealtime() {
    // 1. Langganan stream koleksi 'kegiatan'
    _subKegiatan = FirebaseFirestore.instance
        .collection('kegiatan')
        .snapshots()
        .listen((snapKegiatan) {
      final List<ModelKegiatanAdmin> listKegiatan = [];
      for (var doc in snapKegiatan.docs) {
        final data = doc.data();
        listKegiatan.add(ModelKegiatanAdmin(
          id: data['id'] ?? doc.id,
          judul: data['judul'] ?? '',
          tanggal: DateTime.tryParse(data['tanggal'] ?? '') ?? DateTime.now(),
          waktu: data['waktu'] ?? '07:30 WIB',
          lokasi: data['lokasi'] ?? '',
          kategori: data['kategori'] ?? 'Sosial',
          deskripsi: data['deskripsi'] ?? '',
        ));
      }

      // Urutkan kegiatan: Kegiatan mendatang (termasuk usulan yang baru di-ACC) di posisi atas
      final now = DateTime.now();
      final hariIniMulai = DateTime(now.year, now.month, now.day);

      final mendatang = listKegiatan
          .where((item) => !item.tanggal.isBefore(hariIniMulai))
          .toList()
        ..sort((a, b) => a.tanggal.compareTo(b.tanggal));

      final lampau = listKegiatan
          .where((item) => item.tanggal.isBefore(hariIniMulai))
          .toList()
        ..sort((a, b) => b.tanggal.compareTo(a.tanggal));

      final kegiatanTersusun = [...mendatang, ...lampau];

      if (mounted) {
        setState(() {
          _kegiatanTerdekat = kegiatanTersusun;
          _jumlahKegiatan = listKegiatan.length;
        });
      }
    }, onError: (_) {});

    // 2. Langganan stream koleksi 'users'
    _subAnggota = FirebaseFirestore.instance
        .collection('users')
        .snapshots()
        .listen((snapAnggota) {
      if (mounted) {
        setState(() {
          _jumlahAnggota = snapAnggota.docs.length;
        });
      }
    }, onError: (_) {});

    // 3. Langganan stream koleksi 'galeri'
    _subGaleri = FirebaseFirestore.instance
        .collection('galeri')
        .snapshots()
        .listen((snapGaleri) {
      if (mounted) {
        setState(() {
          _jumlahFoto = snapGaleri.docs.length;
        });
      }
    }, onError: (_) {});
  }

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();

    return SingleChildScrollView(
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Hero Card Biru Sapaan Pengguna & Tanggal
          HeroCard(
            namaPengguna: widget.namaPengguna,
            peran: widget.peran,
            tanggal: now,
          ),
          const SizedBox(height: 16),

          // Kartu Pintasan Panel Pengurus (Khusus Pengurus Inti)
          if (AppConstants.isPengurusInti(widget.peran)) ...[
            InkWell(
              onTap: () {
                Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => HalamanPanelPengurus(
                      namaPengguna: widget.namaPengguna,
                      peran: widget.peran,
                    ),
                  ),
                );
              },
              borderRadius: AppRadius.r16,
              child: Container(
                padding: const EdgeInsets.all(16.0),
                decoration: BoxDecoration(
                  color: AppColors.primaryLight,
                  borderRadius: AppRadius.r16,
                  border: Border.all(color: AppColors.cardBorder),
                ),
                child: Row(
                  children: [
                    const CircleAvatar(
                      backgroundColor: AppColors.primary,
                      child: Icon(Icons.admin_panel_settings, color: AppColors.textWhite),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: const [
                          Text(
                            'Panel Pengurus',
                            style: AppTextStyles.cardTitle,
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Ringkasan usulan, keuangan, dan struktur',
                            style: AppTextStyles.cardSubtitle,
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.arrow_forward_ios, size: 16, color: AppColors.primary),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 16),
          ],

          // 2. 3 Stat Cards Dinamis (Kegiatan, Anggota, Foto)
          Row(
            children: [
              StatCard(
                icon: Icons.event_note_outlined,
                count: '$_jumlahKegiatan',
                label: 'Kegiatan',
              ),
              const SizedBox(width: 10),
              StatCard(
                icon: Icons.people_outline,
                count: '$_jumlahAnggota',
                label: 'Anggota',
              ),
              const SizedBox(width: 10),
              StatCard(
                icon: Icons.photo_camera_outlined,
                count: '$_jumlahFoto',
                label: 'Foto',
              ),
            ],
          ),
          const SizedBox(height: 20),

          // 3. Section "Kegiatan terdekat" with "Lihat semua"
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Kegiatan terdekat',
                style: AppTextStyles.sectionTitle,
              ),
              GestureDetector(
                onTap: () => widget.onPindahTab(1),
                child: const Text(
                  'Lihat semua',
                  style: TextStyle(
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),

          // 4. List Kegiatan Terdekat Dinamis Dari Database
          _kegiatanTerdekat.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(vertical: 24.0),
                    child: Text(
                      'Belum ada kegiatan terdekat',
                      style: TextStyle(color: Colors.grey.shade600, fontSize: 13),
                    ),
                  ),
                )
              : Column(
                  children: _kegiatanTerdekat.take(3).map((item) {
                    return EventCard(
                      judul: item.judul,
                      tanggal: item.tanggal,
                      lokasi: item.lokasi,
                      kategori: item.kategori,
                      onTap: () => widget.onPindahTab(1),
                    );
                  }).toList(),
                ),
        ],
      ),
    );
  }
}
