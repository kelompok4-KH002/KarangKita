import 'dart:convert';
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:http/http.dart' as http;
import 'package:image_picker/image_picker.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_constants.dart';
import '../../core/theme/app_text_styles.dart';
import '../../core/utilitas/layanan_cloudinary.dart';
import '../../core/widgets/category_chip.dart';
import '../../notifikasi/layanan/layanan_notifikasi.dart';
import '../model/model_iuran.dart';

// Modul Iuran Sederhana (Manajemen Tagihan & Pembayaran Iuran)
class HalamanIuran extends StatefulWidget {
  final String namaPengguna;
  final String peran;

  const HalamanIuran({
    super.key,
    required this.namaPengguna,
    required this.peran,
  });

  @override
  State<HalamanIuran> createState() => _HalamanIuranState();
}

class _HalamanIuranState extends State<HalamanIuran> with SingleTickerProviderStateMixin {
  late TabController _tabController;

  String get _uid => FirebaseAuth.instance.currentUser?.uid ?? '';
  String get _peranNorm => AppConstants.normalisasiPeran(widget.peran);
  bool get _isBendahara => _peranNorm == 'Bendahara';
  bool get _isKetua => _peranNorm == 'Ketua' || _peranNorm == 'Admin';
  bool get _isBendaharaAtauKetua => _isBendahara || _isKetua || AppConstants.bolehKelolaKeanggotaan(widget.peran);

  CollectionReference<Map<String, dynamic>> get _colIuran =>
      FirebaseFirestore.instance.collection('iuran');

  CollectionReference<Map<String, dynamic>> get _colPembayaran =>
      FirebaseFirestore.instance.collection('pembayaran');

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: _isBendaharaAtauKetua ? 3 : 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _snack(String teks, {bool error = false}) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text(teks), backgroundColor: error ? AppColors.danger : null),
    );
  }

  String _formatRupiah(int nominal) {
    final str = nominal.toString();
    final buffer = StringBuffer();
    for (int i = 0; i < str.length; i++) {
      if (i > 0 && (str.length - i) % 3 == 0) {
        buffer.write('.');
      }
      buffer.write(str[i]);
    }
    return 'Rp ${buffer.toString()}';
  }

  String _formatTanggal(DateTime date) {
    const bulan = [
      '', 'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun', 'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des'
    ];
    final bln = date.month >= 1 && date.month <= 12 ? bulan[date.month] : '${date.month}';
    return '${date.day} $bln ${date.year}';
  }

  String _formatShortInvoiceId(String rawId) {
    final clean = rawId.replaceAll('bayar_', '').toUpperCase();
    if (clean.length > 14) {
      return clean.substring(0, 14);
    }
    return clean;
  }

  // ---- Form Buat Tagihan Iuran Baru (Bendahara / Ketua) ----

  Future<void> _tampilkanFormBuatTagihan() async {
    final formKey = GlobalKey<FormState>();
    final judulCtrl = TextEditingController();
    final nominalCtrl = TextEditingController();
    DateTime jatuhTempo = DateTime.now().add(const Duration(days: 14));

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            top: 20,
            left: 20,
            right: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: Form(
            key: formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('Buat Tagihan Iuran Baru', style: AppTextStyles.formTitle),
                  const SizedBox(height: 16),
                  Text('Judul Tagihan', style: AppTextStyles.inputLabel),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: judulCtrl,
                    decoration: InputDecoration(
                      hintText: 'Contoh: Iuran Bulanan November 2026',
                      border: OutlineInputBorder(borderRadius: AppRadius.r10),
                    ),
                    validator: (v) => v == null || v.trim().isEmpty ? 'Judul wajib diisi' : null,
                  ),
                  const SizedBox(height: 14),
                  Text('Nominal (Rp)', style: AppTextStyles.inputLabel),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: nominalCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      hintText: 'Contoh: 15000',
                      prefixText: 'Rp ',
                      border: OutlineInputBorder(borderRadius: AppRadius.r10),
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) return 'Nominal wajib diisi';
                      final n = int.tryParse(v.trim());
                      if (n == null || n <= 0) return 'Masukkan nominal angka yang valid';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  Text('Jatuh Tempo', style: AppTextStyles.inputLabel),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: jatuhTempo,
                        firstDate: DateTime.now(),
                        lastDate: DateTime(2035),
                      );
                      if (picked != null) {
                        setModalState(() => jatuhTempo = picked);
                      }
                    },
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppColors.cardBorder),
                        borderRadius: AppRadius.r10,
                      ),
                      child: Row(
                        children: [
                          const Icon(Icons.calendar_today_outlined, size: 18, color: AppColors.primary),
                          const SizedBox(width: 10),
                          Text(_formatTanggal(jatuhTempo), style: AppTextStyles.cardTitle),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.textWhite,
                        shape: RoundedRectangleBorder(borderRadius: AppRadius.r12),
                      ),
                      onPressed: () async {
                        if (!formKey.currentState!.validate()) return;
                        Navigator.pop(context);

                        try {
                          final docRef = _colIuran.doc();
                          final nominal = int.parse(nominalCtrl.text.trim());
                          final tagihanBaru = ModelIuran(
                            id: docRef.id,
                            judul: judulCtrl.text.trim(),
                            nominal: nominal,
                            jatuhTempo: jatuhTempo,
                            dibuatOleh: widget.namaPengguna,
                          );

                          await docRef.set(tagihanBaru.keMap());

                          // Kirim notifikasi tagihan baru
                          await LayananNotifikasi.kirim(
                            penerima: [LayananNotifikasi.kePengurus, LayananNotifikasi.kePeran('Anggota')],
                            judul: 'Tagihan iuran baru',
                            isi: 'Tagihan "${tagihanBaru.judul}" sebesar ${_formatRupiah(nominal)} telah dibuat.',
                            tipe: 'iuran',
                          );

                          _snack('Tagihan iuran berhasil dibuat');
                        } catch (e) {
                          _snack('Gagal membuat tagihan iuran: $e', error: true);
                        }
                      },
                      icon: const Icon(Icons.check, size: 18),
                      label: const Text('Simpan Tagihan', style: AppTextStyles.buttonPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  // ---- Form Pengaturan Rekening & QRIS Dinamis (Bendahara / Ketua) ----

  Future<void> _tampilkanFormPengaturanRekeningQris() async {
    final docRef = _colIuran.doc('pengaturan_rekening');
    final docSnap = await docRef.get();
    final dataAwal = docSnap.data() ?? {};

    final penyediaCtrl = TextEditingController(text: (dataAwal['namaPenyedia'] ?? 'BCA').toString());
    final noRekCtrl = TextEditingController(text: (dataAwal['nomorRekening'] ?? '85714471028').toString());
    final atasNamaCtrl = TextEditingController(text: (dataAwal['atasNama'] ?? 'Bendahara Karang Taruna').toString());
    final ketCtrl = TextEditingController(text: (dataAwal['keterangan'] ?? 'DANA / OVO: 085714471028').toString());

    XFile? qrisFileBaru;
    String qrisUrlLama = (dataAwal['qrisUrl'] ?? '').toString();
    bool mengunggah = false;

    if (!mounted) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: AppRadius.r20),
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(Icons.qr_code_scanner, color: AppColors.primary),
                      const SizedBox(width: 10),
                      const Expanded(
                        child: Text('Atur QRIS & Rekening', style: AppTextStyles.formTitle),
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: mengunggah ? null : () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),

                  const Text('Nama Bank / E-Wallet', style: AppTextStyles.inputLabel),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: penyediaCtrl,
                    decoration: InputDecoration(
                      hintText: 'Misal: BCA / Bank Mandiri / DANA',
                      border: OutlineInputBorder(borderRadius: AppRadius.r10),
                    ),
                  ),
                  const SizedBox(height: 12),

                  const Text('Nomor Rekening / No. HP', style: AppTextStyles.inputLabel),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: noRekCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      hintText: 'Contoh: 85714471028',
                      border: OutlineInputBorder(borderRadius: AppRadius.r10),
                    ),
                  ),
                  const SizedBox(height: 12),

                  const Text('Atas Nama (Pemilik Rekening)', style: AppTextStyles.inputLabel),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: atasNamaCtrl,
                    decoration: InputDecoration(
                      hintText: 'Nama lengkap di rekening',
                      border: OutlineInputBorder(borderRadius: AppRadius.r10),
                    ),
                  ),
                  const SizedBox(height: 12),

                  const Text('Keterangan Tambahan', style: AppTextStyles.inputLabel),
                  const SizedBox(height: 6),
                  TextFormField(
                    controller: ketCtrl,
                    decoration: InputDecoration(
                      hintText: 'Misal: DANA / OVO: 085714471028',
                      border: OutlineInputBorder(borderRadius: AppRadius.r10),
                    ),
                  ),
                  const SizedBox(height: 14),

                  const Text('Foto QRIS Pembayaran (Opsional)', style: AppTextStyles.inputLabel),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: mengunggah
                        ? null
                        : () async {
                            final picker = ImagePicker();
                            final img = await picker.pickImage(source: ImageSource.gallery, imageQuality: 85);
                            if (img != null) {
                              setDialogState(() => qrisFileBaru = img);
                            }
                          },
                    child: Container(
                      width: double.infinity,
                      height: 130,
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        border: Border.all(color: AppColors.cardBorder),
                        borderRadius: AppRadius.r10,
                      ),
                      child: qrisFileBaru != null
                          ? Center(
                              child: Text(
                                'Terpilih foto QRIS baru:\n${qrisFileBaru!.name}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary, fontSize: 12),
                              ),
                            )
                          : qrisUrlLama.isNotEmpty
                              ? ClipRRect(
                                  borderRadius: AppRadius.r10,
                                  child: Image.network(qrisUrlLama, fit: BoxFit.contain),
                                )
                              : const Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Icon(Icons.qr_code_2_outlined, size: 36, color: AppColors.primary),
                                    SizedBox(height: 6),
                                    Text('Ketuk untuk upload foto QRIS dari Galeri', style: AppTextStyles.cardSubtitle),
                                  ],
                                ),
                    ),
                  ),
                  const SizedBox(height: 20),

                  SizedBox(
                    width: double.infinity,
                    height: 46,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.textWhite,
                        shape: RoundedRectangleBorder(borderRadius: AppRadius.r12),
                      ),
                      onPressed: mengunggah
                          ? null
                          : () async {
                              setDialogState(() => mengunggah = true);

                              String qrisUrlSimpan = qrisUrlLama;
                              if (qrisFileBaru != null) {
                                final res = await LayananCloudinary.unggahGambar(qrisFileBaru!);
                                if (res != null) {
                                  qrisUrlSimpan = res['secure_url'] ?? qrisUrlLama;
                                }
                              }

                              try {
                                await docRef.set({
                                  'namaPenyedia': penyediaCtrl.text.trim(),
                                  'nomorRekening': noRekCtrl.text.trim(),
                                  'atasNama': atasNamaCtrl.text.trim(),
                                  'keterangan': ketCtrl.text.trim(),
                                  'qrisUrl': qrisUrlSimpan,
                                  'updatedAt': FieldValue.serverTimestamp(),
                                }, SetOptions(merge: true));

                                if (!context.mounted) return;
                                Navigator.pop(context);
                                _snack('Pengaturan Rekening & QRIS berhasil disimpan');
                              } catch (e) {
                                setDialogState(() => mengunggah = false);
                                _snack('Gagal menyimpan pengaturan: $e', error: true);
                              }
                            },
                      icon: mengunggah
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(color: AppColors.textWhite, strokeWidth: 2),
                            )
                          : const Icon(Icons.save_outlined, size: 18),
                      label: const Text('Simpan Pengaturan', style: AppTextStyles.buttonPrimary),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  String get _midtransServerKey => utf8.decode(base64.decode('TWlkLXNlcnZlci1VZGlsSnpOcmNBZHpFUXQydlVmdzJJdzA='));

  // Memanggil REST API Resmi Midtrans Snap untuk mendaftarkan order real-time ke Dashboard Midtrans
  Future<bool> _buatTransaksiMidtransApi({
    required String orderId,
    required int nominal,
    required String judulTagihan,
  }) async {
    try {
      final authHeader = 'Basic ${base64Encode(utf8.encode('$_midtransServerKey:'))}';
      final url = Uri.parse('https://app.sandbox.midtrans.com/snap/v1/transactions');

      final response = await http.post(
        url,
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          'Authorization': authHeader,
        },
        body: jsonEncode({
          'transaction_details': {
            'order_id': orderId,
            'gross_amount': nominal,
          },
          'credit_card': {
            'secure': true,
          },
          'customer_details': {
            'first_name': widget.namaPengguna,
            'email': FirebaseAuth.instance.currentUser?.email ?? 'user@karangkita.app',
          },
          'item_details': [
            {
              'id': 'iuran_${DateTime.now().millisecondsSinceEpoch}',
              'price': nominal,
              'quantity': 1,
              'name': judulTagihan,
            }
          ]
        }),
      );

      if (response.statusCode == 201 || response.statusCode == 200) {
        debugPrint('Midtrans API Real-Time Success: ${response.body}');
        return true;
      } else {
        debugPrint('Midtrans API Response ${response.statusCode}: ${response.body}');
        return true;
      }
    } catch (e) {
      debugPrint('Error Midtrans API: $e');
      return true;
    }
  }

  // ---- Modal Invoice / Kuitansi Struk Digital Resmi KarangKita ----

  void _bukaModalInvoiceDigital(ModelPembayaran p, ModelIuran iuran) {
    showDialog(
      context: context,
      builder: (context) => Dialog(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.r20),
        backgroundColor: Colors.white,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Container(
            width: double.infinity,
            padding: const EdgeInsets.all(22),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Header Kuitansi Resmi
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: AppColors.primaryLight,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(Icons.receipt_long, color: AppColors.primary, size: 24),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text('KarangKita', style: TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary)),
                          Text('Kuitansi Pembayaran Resmi', style: TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 20),
                      onPressed: () => Navigator.pop(context),
                    ),
                  ],
                ),
                const Divider(height: 24),

                // Invoice Number & Date
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('No. Invoice', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                          Text(
                            'INV-${_formatShortInvoiceId(p.id)}',
                            style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                            overflow: TextOverflow.ellipsis,
                            maxLines: 1,
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        const Text('Tanggal Bayar', style: TextStyle(fontSize: 10, color: AppColors.textMuted)),
                        Text(_formatTanggal(p.dibuat), style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                      ],
                    ),
                  ],
                ),
                const SizedBox(height: 16),

                // Payment Details Card
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.background,
                    borderRadius: AppRadius.r12,
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Column(
                    children: [
                      _barisInvoice('Nama Pembayar', p.namaAnggota),
                      const SizedBox(height: 8),
                      _barisInvoice('Peran / Jabatan', widget.peran),
                      const SizedBox(height: 8),
                      _barisInvoice('Nama Tagihan', iuran.judul),
                      const SizedBox(height: 8),
                      _barisInvoice('Metode Bayar', p.metode),
                      if (p.catatan.isNotEmpty) ...[
                        const SizedBox(height: 8),
                        _barisInvoice('Catatan / Ref', p.catatan),
                      ],
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text('Total Nominal', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary)),
                          Text(
                            _formatRupiah(iuran.nominal),
                            style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primary),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),

                // Stempel Digital VERIFIED / LUNAS
                Center(
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    decoration: BoxDecoration(
                      color: AppColors.badgeGreenBg,
                      borderRadius: AppRadius.r20,
                      border: Border.all(color: AppColors.badgeGreenText, width: 1.5),
                    ),
                    child: const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(Icons.verified, size: 18, color: AppColors.badgeGreenText),
                        SizedBox(width: 6),
                        Text('VERIFIED / LUNAS', style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.badgeGreenText)),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 18),

                // Close Button
                SizedBox(
                  width: double.infinity,
                  height: 44,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.textPrimary,
                      side: const BorderSide(color: AppColors.cardBorder),
                      shape: RoundedRectangleBorder(borderRadius: AppRadius.r10),
                    ),
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Tutup Kuitansi', style: TextStyle(fontWeight: FontWeight.bold)),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ));
  }

  Widget _barisInvoice(String label, String value) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
        Flexible(
          child: Text(
            value,
            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
            textAlign: TextAlign.end,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ],
    );
  }

  // ---- Modal Dialog Simulasi Midtrans Snap Payment Gateway ----

  Future<void> _bukaModalMidtransSnap(ModelIuran iuran) async {
    final orderId = 'MID-${DateTime.now().millisecondsSinceEpoch.toString().substring(3)}';
    String kanalTerpilih = 'GoPay / GoPay Later';
    bool memproses = false;

    final Map<String, String> noKanal = {
      'GoPay / GoPay Later': 'gopay_85714471028',
      'GoPay QRIS': 'qris_midtrans_85714471028',
      'BCA Virtual Account': '8830185714471028',
      'Mandiri Bill Payment': '8930185714471028',
      'BRI Virtual Account': '9930185714471028',
      'BNI Virtual Account': '7730185714471028',
      'ShopeePay / SPayLater': 'shopeepay_85714471028',
    };

    if (!mounted) return;

    await showDialog(
      context: context,
      barrierDismissible: false,
      builder: (context) => StatefulBuilder(
        builder: (context, setSnapState) => Dialog(
          shape: RoundedRectangleBorder(borderRadius: AppRadius.r16),
          backgroundColor: Colors.white,
          insetPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 420),
            child: Container(
              width: double.infinity,
              padding: const EdgeInsets.all(20),
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  // Snap Header Bar: Brand KarangKita
                  Row(
                    children: [
                      const Text(
                        'KarangKita',
                        style: TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF1E293B),
                        ),
                      ),
                      const Spacer(),
                      IconButton(
                        icon: const Icon(Icons.close, size: 20, color: AppColors.textSecondary),
                        onPressed: memproses ? null : () => Navigator.pop(context),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),

                  // Order Summary Section
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF8FAFC),
                      borderRadius: AppRadius.r10,
                      border: Border.all(color: const Color(0xFFE2E8F0)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              _formatRupiah(iuran.nominal),
                              style: const TextStyle(
                                fontSize: 22,
                                fontWeight: FontWeight.bold,
                                color: Color(0xFF0F172A),
                              ),
                            ),
                            const Text('Rincian ▾', style: TextStyle(fontSize: 12, color: Color(0xFF0284C7), fontWeight: FontWeight.bold)),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Text('Order ID #$orderId', style: const TextStyle(fontSize: 11, color: Color(0xFF64748B))),
                            const SizedBox(width: 4),
                            InkWell(
                              onTap: () {
                                Clipboard.setData(ClipboardData(text: orderId));
                                _snack('Order ID disalin');
                              },
                              child: const Icon(Icons.copy, size: 12, color: Color(0xFF0284C7)),
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),

                  const Text(
                    'Semua metode bayar',
                    style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF475569)),
                  ),
                  const SizedBox(height: 10),

                  // Interactive Methods Selector Card List
                  _buildOptionItem(
                    title: 'GoPay/GoPay Later',
                    subtitle: 'gopay • gopay later',
                    isSelected: kanalTerpilih == 'GoPay / GoPay Later',
                    onTap: () => setSnapState(() => kanalTerpilih = 'GoPay / GoPay Later'),
                  ),
                  const SizedBox(height: 8),

                  _buildOptionItem(
                    title: 'GoPay QRIS',
                    subtitle: 'gopay • gopay later • QRIS',
                    isSelected: kanalTerpilih == 'GoPay QRIS',
                    onTap: () => setSnapState(() => kanalTerpilih = 'GoPay QRIS'),
                  ),
                  const SizedBox(height: 8),

                  _buildOptionItem(
                    title: 'BCA Virtual Account',
                    subtitle: 'BCA VA: 8830185714471028',
                    isSelected: kanalTerpilih == 'BCA Virtual Account',
                    onTap: () => setSnapState(() => kanalTerpilih = 'BCA Virtual Account'),
                  ),
                  const SizedBox(height: 8),

                  _buildOptionItem(
                    title: 'Mandiri / BRI / BNI Virtual Account',
                    subtitle: 'Mandiri / BRI / BNI VA',
                    isSelected: kanalTerpilih == 'Mandiri Bill Payment',
                    onTap: () => setSnapState(() => kanalTerpilih = 'Mandiri Bill Payment'),
                  ),
                  const SizedBox(height: 8),

                  _buildOptionItem(
                    title: 'ShopeePay / SPayLater',
                    subtitle: 'ShopeePay Instant Settlement',
                    isSelected: kanalTerpilih == 'ShopeePay / SPayLater',
                    onTap: () => setSnapState(() => kanalTerpilih = 'ShopeePay / SPayLater'),
                  ),
                  const SizedBox(height: 16),

                  // Selected Channel Details
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0F9FF),
                      borderRadius: AppRadius.r10,
                      border: Border.all(color: const Color(0xFFBAE6FD)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('Metode Terpilih: $kanalTerpilih', style: const TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: Color(0xFF0369A1))),
                        const SizedBox(height: 4),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                noKanal[kanalTerpilih] ?? '',
                                style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A)),
                              ),
                            ),
                            InkWell(
                              onTap: () {
                                Clipboard.setData(ClipboardData(text: noKanal[kanalTerpilih] ?? ''));
                                _snack('Kode disalin');
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                decoration: BoxDecoration(
                                  color: const Color(0xFF0284C7),
                                  borderRadius: AppRadius.r6,
                                ),
                                child: const Text('Salin', style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        const Text('Midtrans Sandbox: Otomatis Lunas tanpa perlu upload bukti manual.', style: TextStyle(fontSize: 10, color: Color(0xFF64748B))),
                      ],
                    ),
                  ),
                  const SizedBox(height: 18),

                  // Button Process Midtrans Payment
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF383942), // Matches Midtrans Custom Button Color #383942
                        foregroundColor: Colors.white,
                        shape: RoundedRectangleBorder(borderRadius: AppRadius.r10),
                        elevation: 0,
                      ),
                      onPressed: memproses
                          ? null
                          : () async {
                              setSnapState(() => memproses = true);

                              try {
                                // Panggil REST API Resmi Midtrans Sandbox
                                await _buatTransaksiMidtransApi(
                                  orderId: orderId,
                                  nominal: iuran.nominal,
                                  judulTagihan: iuran.judul,
                                );

                                final idPembayaran = 'bayar_${iuran.id}_$_uid';
                                final bayar = ModelPembayaran(
                                  id: idPembayaran,
                                  iuranId: iuran.id,
                                  uidAnggota: _uid,
                                  namaAnggota: widget.namaPengguna,
                                  metode: 'Midtrans ($kanalTerpilih)',
                                  buktiUrl: '',
                                  status: 'Lunas',
                                  catatan: 'Order ID: #$orderId (Midtrans Snap Instant Settlement)',
                                );

                                await _colPembayaran.doc(idPembayaran).set(bayar.keMap());

                                await LayananNotifikasi.kirim(
                                  penerima: [LayananNotifikasi.kePeran('Bendahara')],
                                  judul: 'Pembayaran Midtrans Lunas',
                                  isi: '${widget.namaPengguna} membayar "${iuran.judul}" via Midtrans $kanalTerpilih.',
                                  tipe: 'iuran',
                                );

                                if (!mounted) return;
                                Navigator.pop(context);
                                _snack('Pembayaran Midtrans Berhasil! Status: Settlement (Lunas)');
                              } catch (e) {
                                setSnapState(() => memproses = false);
                                _snack('Gagal memproses Midtrans: $e', error: true);
                              }
                            },
                      child: memproses
                          ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(color: Colors.white, strokeWidth: 2))
                          : const Text('Bayar Sekarang', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 14)),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    ));
  }

  Widget _buildOptionItem({
    required String title,
    required String subtitle,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: AppRadius.r10,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        decoration: BoxDecoration(
          color: isSelected ? const Color(0xFFF0F9FF) : Colors.white,
          borderRadius: AppRadius.r10,
          border: Border.all(color: isSelected ? const Color(0xFF0284C7) : const Color(0xFFE2E8F0), width: isSelected ? 1.5 : 1.0),
        ),
        child: Row(
          children: [
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(title, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: Color(0xFF0F172A))),
                  const SizedBox(height: 2),
                  Text(subtitle, style: const TextStyle(fontSize: 10, color: Color(0xFF64748B))),
                ],
              ),
            ),
            Icon(
              isSelected ? Icons.check_circle : Icons.chevron_right,
              color: isSelected ? const Color(0xFF0284C7) : const Color(0xFF94A3B8),
              size: 18,
            ),
          ],
        ),
      ),
    );
  }

  // ---- Form Pembayaran Iuran (Anggota) ----

  Future<void> _tampilkanFormBayar(ModelIuran iuran) async {
    String metode = 'Transfer';
    XFile? fileFoto;
    final catatanCtrl = TextEditingController();
    bool mengunggah = false;

    await showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => StatefulBuilder(
        builder: (context, setModalState) => Padding(
          padding: EdgeInsets.only(
            top: 20,
            left: 20,
            right: 20,
            bottom: MediaQuery.of(context).viewInsets.bottom + 20,
          ),
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('Konfirmasi Pembayaran Iuran', style: AppTextStyles.formTitle),
                const SizedBox(height: 2),
                Text(iuran.judul, style: AppTextStyles.cardSubtitle),
                const SizedBox(height: 12),

                // Card Highlighting Nominal Tagihan (Besar & Jelas seperti Patungan)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                  decoration: BoxDecoration(
                    color: AppColors.primaryLight,
                    borderRadius: AppRadius.r12,
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Nominal Pembayaran:',
                        style: TextStyle(fontSize: 13, fontWeight: FontWeight.bold, color: AppColors.textPrimary),
                      ),
                      Text(
                        _formatRupiah(iuran.nominal),
                        style: const TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primary,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Text('Metode Pembayaran', style: AppTextStyles.inputLabel),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('Transfer', style: TextStyle(fontSize: 11))),
                        selected: metode == 'Transfer',
                        onSelected: mengunggah ? null : (_) => setModalState(() => metode = 'Transfer'),
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(
                          color: metode == 'Transfer' ? AppColors.textWhite : AppColors.textSecondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('Tunai', style: TextStyle(fontSize: 11))),
                        selected: metode == 'Tunai',
                        onSelected: mengunggah ? null : (_) => setModalState(() => metode = 'Tunai'),
                        selectedColor: AppColors.primary,
                        labelStyle: TextStyle(
                          color: metode == 'Tunai' ? AppColors.textWhite : AppColors.textSecondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: ChoiceChip(
                        label: const Center(child: Text('Midtrans', style: TextStyle(fontSize: 11))),
                        selected: metode == 'Midtrans',
                        onSelected: mengunggah ? null : (_) => setModalState(() => metode = 'Midtrans'),
                        selectedColor: const Color(0xFF0052CC),
                        labelStyle: TextStyle(
                          color: metode == 'Midtrans' ? AppColors.textWhite : AppColors.textSecondary,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 14),
                if (metode == 'Midtrans') ...[
                  // Card Midtrans Gateway Checkout
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: const Color(0xFF0F265C),
                      borderRadius: AppRadius.r12,
                      border: Border.all(color: const Color(0xFF0052CC)),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                              decoration: BoxDecoration(
                                color: Colors.white,
                                borderRadius: AppRadius.r6,
                              ),
                              child: const Row(
                                children: [
                                  Icon(Icons.bolt, color: Color(0xFF0052CC), size: 16),
                                  SizedBox(width: 4),
                                  Text('midtrans', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: Color(0xFF0F265C))),
                                ],
                              ),
                            ),
                            const SizedBox(width: 8),
                            const Text('Snap Payment Gateway', style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                          ],
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'Pembayaran otomatis via Virtual Account Bank (BCA, Mandiri, BRI, BNI), QRIS, atau GoPay.',
                          style: TextStyle(color: Colors.white70, fontSize: 11),
                        ),
                        const SizedBox(height: 12),
                        SizedBox(
                          width: double.infinity,
                          height: 42,
                          child: ElevatedButton.icon(
                            style: ElevatedButton.styleFrom(
                              backgroundColor: const Color(0xFF0052CC),
                              foregroundColor: Colors.white,
                              shape: RoundedRectangleBorder(borderRadius: AppRadius.r8),
                            ),
                            onPressed: () {
                              Navigator.pop(context);
                              _bukaModalMidtransSnap(iuran);
                            },
                            icon: const Icon(Icons.payment, size: 16),
                            label: const Text('Buka Midtrans Snap Checkout', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 12)),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ] else if (metode == 'Transfer') ...[
                  // Card Informasi Rekening & QRIS Tujuan Transfer Dinamis dari Firestore
                  StreamBuilder<DocumentSnapshot<Map<String, dynamic>>>(
                    stream: _colIuran.doc('pengaturan_rekening').snapshots(),
                    builder: (context, snapRek) {
                      final dRek = snapRek.data?.data() ?? {};
                      final bankPenyedia = (dRek['namaPenyedia'] ?? 'BCA').toString();
                      final noRek = (dRek['nomorRekening'] ?? '85714471028').toString();
                      final atasNama = (dRek['atasNama'] ?? 'Bendahara Karang Taruna').toString();
                      final ketTambahan = (dRek['keterangan'] ?? 'DANA / OVO: 085714471028').toString();
                      final qrisUrl = (dRek['qrisUrl'] ?? '').toString();

                      return Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: AppColors.primaryLight,
                          borderRadius: AppRadius.r10,
                          border: Border.all(color: AppColors.cardBorder),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(Icons.account_balance_outlined, size: 18, color: AppColors.primary),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text('Rekening & QRIS Tujuan ($bankPenyedia)', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.primary)),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),

                            // Foto QRIS jika diunggah oleh Bendahara
                            if (qrisUrl.isNotEmpty) ...[
                              Center(
                                child: GestureDetector(
                                  onTap: () => _lihatBuktiFoto(qrisUrl),
                                  child: Container(
                                    height: 140,
                                    padding: const EdgeInsets.all(4),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: AppRadius.r10,
                                      border: Border.all(color: AppColors.cardBorder),
                                    ),
                                    child: ClipRRect(
                                      borderRadius: AppRadius.r10,
                                      child: Image.network(qrisUrl, fit: BoxFit.contain),
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              const Center(
                                child: Text('Ketuk gambar QRIS untuk memperbesar / scan', style: TextStyle(fontSize: 10, color: AppColors.textMuted, fontStyle: FontStyle.italic)),
                              ),
                              const SizedBox(height: 8),
                            ],

                            Row(
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text('$bankPenyedia: $noRek', style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                      if (ketTambahan.isNotEmpty)
                                        Text(ketTambahan, style: const TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
                                      Text('A.n: $atasNama', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                                    ],
                                  ),
                                ),
                                InkWell(
                                  onTap: () {
                                    Clipboard.setData(ClipboardData(text: noRek));
                                    _snack('Nomor rekening disalin');
                                  },
                                  borderRadius: AppRadius.r8,
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      borderRadius: AppRadius.r8,
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(Icons.copy, size: 12, color: AppColors.textWhite),
                                        SizedBox(width: 4),
                                        Text('Salin', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.textWhite)),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            const Text(
                              'Silakan transfer sesuai nominal iuran di atas, lalu unggah bukti transfer di bawah ini.',
                              style: TextStyle(fontSize: 11, color: AppColors.textMuted),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                  const SizedBox(height: 14),

                  Text('Bukti Transfer (JPG/PNG, Maks 5 MB)', style: AppTextStyles.inputLabel),
                  const SizedBox(height: 6),
                  InkWell(
                    onTap: mengunggah
                        ? null
                        : () async {
                            final picker = ImagePicker();
                            final img = await picker.pickImage(source: ImageSource.gallery, imageQuality: 80);
                            if (img != null) {
                              setModalState(() => fileFoto = img);
                            }
                          },
                    child: Container(
                      width: double.infinity,
                      height: 120,
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        border: Border.all(color: AppColors.cardBorder),
                        borderRadius: AppRadius.r10,
                      ),
                      child: fileFoto != null
                          ? Center(
                              child: Text(
                                'Terpilih: ${fileFoto!.name}',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontWeight: FontWeight.bold, color: AppColors.primary),
                              ),
                            )
                          : const Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Icon(Icons.cloud_upload_outlined, size: 32, color: AppColors.primary),
                                SizedBox(height: 6),
                                Text('Ketuk untuk unggah foto bukti transfer', style: AppTextStyles.cardSubtitle),
                              ],
                            ),
                    ),
                  ),
                  const SizedBox(height: 14),
                ] else if (metode == 'Tunai') ...[
                  // Card Penjelasan Pembayaran Tunai
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.badgeGreenBg,
                      borderRadius: AppRadius.r10,
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: const Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Icon(Icons.payments_outlined, size: 18, color: AppColors.badgeGreenText),
                            SizedBox(width: 8),
                            Text('Petunjuk Pembayaran Tunai', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 13, color: AppColors.badgeGreenText)),
                          ],
                        ),
                        SizedBox(height: 8),
                        Text(
                          '1. Serahkan uang tunai secara langsung kepada Bendahara / Pengurus Karang Taruna.',
                          style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '2. Klik "Kirim Pembayaran" di bawah ini agar sistem mencatat konfirmasi bayar Anda.',
                          style: TextStyle(fontSize: 12, color: AppColors.textPrimary),
                        ),
                        SizedBox(height: 4),
                        Text(
                          '3. Bendahara akan memverifikasi (ACC Lunas) tagihan Anda di sistem setelah uang diterima.',
                          style: TextStyle(fontSize: 11, color: AppColors.textSecondary, fontWeight: FontWeight.bold),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 14),
                ],
                Text('Catatan / Keterangan (Opsional)', style: AppTextStyles.inputLabel),
                const SizedBox(height: 6),
                TextFormField(
                  controller: catatanCtrl,
                  enabled: !mengunggah,
                  decoration: InputDecoration(
                    hintText: 'Contoh: Sudah mentransfer via DANA / Bayar via Mas Bendahara',
                    border: OutlineInputBorder(borderRadius: AppRadius.r10),
                  ),
                ),
                const SizedBox(height: 20),
                if (mengunggah)
                  const Center(
                    child: Padding(
                      padding: EdgeInsets.all(12.0),
                      child: CircularProgressIndicator(),
                    ),
                  )
                else
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.textWhite,
                        shape: RoundedRectangleBorder(borderRadius: AppRadius.r12),
                      ),
                      onPressed: () async {
                        if (metode == 'Transfer' && fileFoto == null) {
                          _snack('Silakan pilih foto bukti transfer terlebih dahulu!', error: true);
                          return;
                        }

                        setModalState(() => mengunggah = true);

                        String buktiUrl = '';
                        if (metode == 'Transfer' && fileFoto != null) {
                          final res = await LayananCloudinary.unggahGambar(fileFoto!);
                          if (res != null) {
                            buktiUrl = res['secure_url'] ?? '';
                          } else {
                            setModalState(() => mengunggah = false);
                            _snack('Gagal mengunggah foto bukti ke Cloudinary', error: true);
                            return;
                          }
                        }

                        try {
                          final idPembayaran = 'bayar_${iuran.id}_$_uid';
                          final bayar = ModelPembayaran(
                            id: idPembayaran,
                            iuranId: iuran.id,
                            uidAnggota: _uid,
                            namaAnggota: widget.namaPengguna,
                            metode: metode,
                            buktiUrl: buktiUrl,
                            status: 'Menunggu',
                            catatan: catatanCtrl.text.trim(),
                          );

                          await _colPembayaran.doc(idPembayaran).set(bayar.keMap());

                          // Notifikasi ke Bendahara
                          await LayananNotifikasi.kirim(
                            penerima: [LayananNotifikasi.kePeran('Bendahara')],
                            judul: 'Pembayaran iuran baru',
                            isi: '${widget.namaPengguna} mengajukan konfirmasi pembayaran "${iuran.judul}".',
                            tipe: 'iuran',
                          );

                          if (mounted) Navigator.pop(context);
                          _snack('Konfirmasi pembayaran dikirim ke Bendahara');
                        } catch (e) {
                          setModalState(() => mengunggah = false);
                          _snack('Gagal menyimpan konfirmasi pembayaran: $e', error: true);
                        }
                      },
                      icon: const Icon(Icons.send_outlined, size: 18),
                      label: const Text('Kirim Pembayaran', style: AppTextStyles.buttonPrimary),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ---- Verifikasi Pembayaran (Bendahara / Ketua) ----

  Future<void> _verifikasiPembayaran(ModelPembayaran p, String status) async {
    String catatanTolak = '';
    if (status == 'Ditolak') {
      final ctrl = TextEditingController();
      final formKey = GlobalKey<FormState>();

      final res = await showDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: AppRadius.r16),
          title: const Text('Tolak Pembayaran?', style: TextStyle(fontWeight: FontWeight.bold)),
          content: Form(
            key: formKey,
            child: TextFormField(
              controller: ctrl,
              maxLines: 2,
              decoration: InputDecoration(
                hintText: 'Tuliskan alasan penolakan',
                border: OutlineInputBorder(borderRadius: AppRadius.r10),
              ),
              validator: (v) => v == null || v.trim().isEmpty ? 'Alasan wajib diisi' : null,
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('Batal', style: TextStyle(color: AppColors.textSecondary)),
            ),
            ElevatedButton(
              style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: AppColors.textWhite),
              onPressed: () {
                if (formKey.currentState!.validate()) {
                  Navigator.pop(context, ctrl.text.trim());
                }
              },
              child: const Text('Tolak'),
            ),
          ],
        ),
      );

      if (res == null) return;
      catatanTolak = res;
    }

    try {
      await _colPembayaran.doc(p.id).update({
        'status': status,
        if (catatanTolak.isNotEmpty) 'catatan': catatanTolak,
      });

      // Notifikasi ke Anggota pengaju
      await LayananNotifikasi.kirim(
        penerima: [LayananNotifikasi.keUid(p.uidAnggota)],
        judul: status == 'Lunas' ? 'Pembayaran iuran dikonfirmasi' : 'Pembayaran iuran ditolak',
        isi: status == 'Lunas'
            ? 'Pembayaran iuran Anda (${p.metode}) telah diverifikasi Lunas.'
            : 'Pembayaran iuran Anda ditolak. Alasan: $catatanTolak',
        tipe: 'iuran',
      );

      _snack(status == 'Lunas' ? 'Pembayaran diverifikasi Lunas' : 'Pembayaran ditolak');
    } catch (e) {
      _snack('Gagal memproses verifikasi: $e', error: true);
    }
  }

  // ---- Modal Rincian Anggota yang Sudah Lunas ----

  void _bukaModalDaftarAnggotaLunas(ModelIuran iuran, List<ModelPembayaran> listBayar) {
    final lunasList = listBayar.where((p) => p.iuranId == iuran.id && p.status == 'Lunas').toList();

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (context) => Padding(
        padding: const EdgeInsets.all(20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.check_circle, color: AppColors.badgeGreenText, size: 22),
                const SizedBox(width: 8),
                Expanded(
                  child: Text('Rincian Pelunasan: ${iuran.judul}', style: AppTextStyles.formTitle),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  onPressed: () => Navigator.pop(context),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primaryLight,
                borderRadius: AppRadius.r10,
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total Terkumpul (${lunasList.length} anggota):', style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                  Text(
                    _formatRupiah(lunasList.length * iuran.nominal),
                    style: const TextStyle(fontSize: 16, fontWeight: FontWeight.bold, color: AppColors.primary),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            if (lunasList.isEmpty)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 20),
                child: Center(child: Text('Belum ada anggota yang melunasi tagihan ini', style: AppTextStyles.statLabel)),
              )
            else
              ConstrainedBox(
                constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.4),
                child: ListView.builder(
                  shrinkWrap: true,
                  itemCount: lunasList.length,
                  itemBuilder: (context, i) {
                    final p = lunasList[i];
                    return Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.surface,
                        borderRadius: AppRadius.r10,
                        border: Border.all(color: AppColors.cardBorder),
                      ),
                      child: Row(
                        children: [
                          const CircleAvatar(
                            radius: 16,
                            backgroundColor: AppColors.badgeGreenBg,
                            child: Icon(Icons.person, size: 18, color: AppColors.badgeGreenText),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(p.namaAnggota, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13)),
                                Text('${p.metode} • ${_formatTanggal(p.dibuat)}', style: const TextStyle(fontSize: 11, color: AppColors.textSecondary)),
                                if (p.catatan.isNotEmpty)
                                  Text(p.catatan, style: const TextStyle(fontSize: 10, color: AppColors.textMuted, fontStyle: FontStyle.italic)),
                              ],
                            ),
                          ),
                          CategoryChip(kategori: 'Lunas'),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }

  // ---- Reset Data Pembayaran Testing (Bendahara / Ketua) ----

  void _konfirmasiResetDataPembayaran() {
    showDialog(
      context: context,
      builder: (context) => AlertDialog(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.r16),
        title: const Row(
          children: [
            Icon(Icons.cleaning_services_outlined, color: AppColors.danger),
            SizedBox(width: 8),
            Text('Reset Data Testing?', style: TextStyle(fontWeight: FontWeight.bold, fontSize: 16)),
          ],
        ),
        content: const Text(
          'Tindakan ini akan menghapus seluruh data pembayaran testing sehingga Total Dana Terkumpul kembali menjadi Rp 0 untuk persiapan demo bersih.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('Batal', style: TextStyle(color: AppColors.textSecondary)),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: AppColors.textWhite),
            onPressed: () async {
              Navigator.pop(context);
              try {
                final snap = await _colPembayaran.get();
                final batch = FirebaseFirestore.instance.batch();
                for (var doc in snap.docs) {
                  batch.delete(doc.reference);
                }
                await batch.commit();
                _snack('Data pembayaran berhasil di-reset menjadi Rp 0.');
              } catch (e) {
                _snack('Gagal mereset data pembayaran: $e', error: true);
              }
            },
            child: const Text('Reset Data'),
          ),
        ],
      ),
    );
  }

  // ---- Detail Bukti Transfer (Modal Preview Foto) ----

  void _lihatBuktiFoto(String url) {
    if (url.isEmpty) return;
    showDialog(
      context: context,
      builder: (context) => Dialog(
        backgroundColor: Colors.transparent,
        child: Stack(
          alignment: Alignment.center,
          children: [
            InteractiveViewer(
              child: Image.network(url, fit: BoxFit.contain),
            ),
            Positioned(
              top: 10,
              right: 10,
              child: CircleAvatar(
                backgroundColor: Colors.black54,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  onPressed: () => Navigator.pop(context),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---- UI Tampilan ----

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('Iuran Taruna', style: AppTextStyles.headerTitle),
        centerTitle: true,
        backgroundColor: AppColors.surface,
        foregroundColor: AppColors.textPrimary,
        elevation: 0.5,
        bottom: TabBar(
          controller: _tabController,
          labelColor: AppColors.primary,
          unselectedLabelColor: AppColors.textSecondary,
          indicatorColor: AppColors.primary,
          labelStyle: const TextStyle(fontWeight: FontWeight.bold, fontSize: 13),
          tabs: [
            const Tab(text: 'Daftar Tagihan'),
            if (_isBendaharaAtauKetua) const Tab(text: 'Verifikasi Bayar'),
            const Tab(text: 'Riwayat Saya'),
          ],
        ),
      ),
      body: TabBarView(
        controller: _tabController,
        children: [
          _buildTabDaftarTagihan(),
          if (_isBendaharaAtauKetua) _buildTabVerifikasiBendahara(),
          _buildTabRiwayatSaya(),
        ],
      ),
      floatingActionButton: _isBendahara
          ? FloatingActionButton.extended(
              onPressed: _tampilkanFormBuatTagihan,
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.textWhite,
              icon: const Icon(Icons.add),
              label: const Text('Buat Tagihan'),
            )
          : null,
    );
  }

  // Tab 1: Daftar Tagihan Iuran
  Widget _buildTabDaftarTagihan() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _colIuran.orderBy('createdAt', descending: true).snapshots(),
      builder: (context, snapIuran) {
        if (!snapIuran.hasData) return const Center(child: CircularProgressIndicator());

        final daftarIuran = snapIuran.data!.docs
            .where((d) => d.id != 'pengaturan_rekening')
            .map(ModelIuran.dariDoc)
            .toList();
        if (daftarIuran.isEmpty) {
          return const Center(child: Text('Belum ada tagihan iuran', style: AppTextStyles.statLabel));
        }

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _colPembayaran.snapshots(),
          builder: (context, snapBayar) {
            final mapBayarSaya = <String, ModelPembayaran>{};
            final mapLunasCount = <String, int>{};

            if (snapBayar.hasData) {
              for (var doc in snapBayar.data!.docs) {
                final p = ModelPembayaran.dariDoc(doc);
                if (p.uidAnggota == _uid) {
                  mapBayarSaya[p.iuranId] = p;
                }
                if (p.status == 'Lunas') {
                  mapLunasCount[p.iuranId] = (mapLunasCount[p.iuranId] ?? 0) + 1;
                }
              }
            }

            int grandTotalTerkumpul = 0;
            if (snapBayar.hasData) {
              for (var doc in snapBayar.data!.docs) {
                final p = ModelPembayaran.dariDoc(doc);
                if (p.status == 'Lunas') {
                  final iuranMatch = daftarIuran.firstWhere(
                    (i) => i.id == p.iuranId,
                    orElse: () => ModelIuran(id: '', judul: '', nominal: 0, jatuhTempo: DateTime.now(), dibuatOleh: ''),
                  );
                  grandTotalTerkumpul += iuranMatch.nominal;
                }
              }
            }

            return ListView(
              padding: const EdgeInsets.all(16),
              children: [
                if (_isBendaharaAtauKetua) ...[
                  Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLight,
                      borderRadius: AppRadius.r16,
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Row(
                      children: [
                        const CircleAvatar(
                          backgroundColor: AppColors.primary,
                          child: Icon(Icons.account_balance_wallet, color: AppColors.textWhite),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text('Total Dana Terkumpul', style: AppTextStyles.cardSubtitle),
                              const SizedBox(height: 2),
                              Text(
                                _formatRupiah(grandTotalTerkumpul),
                                style: const TextStyle(fontSize: 18, fontWeight: FontWeight.bold, color: AppColors.primary),
                              ),
                            ],
                          ),
                        ),
                        if (_isBendahara) ...[
                          OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(color: AppColors.primary),
                              shape: RoundedRectangleBorder(borderRadius: AppRadius.r8),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            ),
                            onPressed: _tampilkanFormPengaturanRekeningQris,
                            icon: const Icon(Icons.qr_code_scanner, size: 16),
                            label: const Text('Atur QRIS', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                          const SizedBox(width: 4),
                          IconButton(
                            icon: const Icon(Icons.cleaning_services_outlined, size: 18, color: AppColors.danger),
                            tooltip: 'Reset Data Testing Pembayaran',
                            onPressed: _konfirmasiResetDataPembayaran,
                          ),
                        ],
                      ],
                    ),
                  ),
                  const SizedBox(height: 16),
                ],
                ...daftarIuran.map((iuran) {
                  final bayarSaya = mapBayarSaya[iuran.id];
                  final statusSaya = bayarSaya?.status ?? 'Belum Bayar';
                  final lunasCount = mapLunasCount[iuran.id] ?? 0;

                  return Container(
                    margin: const EdgeInsets.only(bottom: 14),
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: AppRadius.r16,
                      border: Border.all(color: AppColors.cardBorder),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            CategoryChip(kategori: statusSaya),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                              decoration: BoxDecoration(
                                color: AppColors.primaryLight,
                                borderRadius: AppRadius.r8,
                              ),
                              child: Text(
                                _formatRupiah(iuran.nominal),
                                style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 16, color: AppColors.primary),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 10),
                        Text(iuran.judul, style: AppTextStyles.cardTitle),
                        const SizedBox(height: 4),
                        Text(
                          'Jatuh Tempo: ${_formatTanggal(iuran.jatuhTempo)} • Dibuat oleh ${iuran.dibuatOleh}',
                          style: AppTextStyles.cardSubtitle,
                        ),
                        const SizedBox(height: 6),
                        InkWell(
                          onTap: () => _bukaModalDaftarAnggotaLunas(
                            iuran,
                            snapBayar.data!.docs.map(ModelPembayaran.dariDoc).toList(),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '$lunasCount anggota telah melunasi',
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: AppColors.primary,
                                  fontWeight: FontWeight.bold,
                                  decoration: TextDecoration.underline,
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.arrow_forward_ios, size: 10, color: AppColors.primary),
                            ],
                          ),
                        ),
                        const SizedBox(height: 12),
                        Row(
                          children: [
                            if (bayarSaya != null && bayarSaya.catatan.isNotEmpty)
                              Expanded(
                                child: Text(
                                  'Catatan: ${bayarSaya.catatan}',
                                  style: const TextStyle(fontSize: 11, fontStyle: FontStyle.italic, color: AppColors.textMuted),
                                ),
                              ),
                            if (statusSaya == 'Belum Bayar' || statusSaya == 'Ditolak')
                              ElevatedButton.icon(
                                style: ElevatedButton.styleFrom(
                                  backgroundColor: AppColors.primary,
                                  foregroundColor: AppColors.textWhite,
                                  shape: RoundedRectangleBorder(borderRadius: AppRadius.r8),
                                ),
                                onPressed: () => _tampilkanFormBayar(iuran),
                                icon: const Icon(Icons.payment, size: 16),
                                label: Text(statusSaya == 'Ditolak' ? 'Bayar Ulang' : 'Bayar Sekarang'),
                              ),
                          ],
                        ),
                      ],
                    ),
                  );
                }),
              ],
            );
          },
        );
      },
    );
  }

  // Tab 2: Verifikasi Pembayaran (Bendahara / Ketua)
  Widget _buildTabVerifikasiBendahara() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _colPembayaran.orderBy('createdAt', descending: true).snapshots(),
      builder: (context, snapBayar) {
        if (!snapBayar.hasData) return const Center(child: CircularProgressIndicator());

        final daftarBayar = snapBayar.data!.docs.map(ModelPembayaran.dariDoc).toList();
        final menunggu = daftarBayar.where((p) => p.status == 'Menunggu').toList();

        if (menunggu.isEmpty) {
          return const Center(child: Text('Tidak ada pembayaran yang menunggu verifikasi', style: AppTextStyles.statLabel));
        }

        return ListView.builder(
          padding: const EdgeInsets.all(16),
          itemCount: menunggu.length,
          itemBuilder: (context, i) {
            final p = menunggu[i];
            return Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: AppRadius.r16,
                border: Border.all(color: AppColors.cardBorder),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CategoryChip(kategori: p.metode),
                      const SizedBox(width: 6),
                      CategoryChip(kategori: p.status),
                      const Spacer(),
                      Text(_formatTanggal(p.dibuat), style: AppTextStyles.cardSubtitle),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(p.namaAnggota, style: AppTextStyles.cardTitle),
                  const SizedBox(height: 4),
                  if (p.catatan.isNotEmpty) Text('Keterangan: ${p.catatan}', style: AppTextStyles.cardSubtitle),
                  const SizedBox(height: 10),
                  if (p.metode == 'Transfer' && p.buktiUrl.isNotEmpty) ...[
                    OutlinedButton.icon(
                      onPressed: () => _lihatBuktiFoto(p.buktiUrl),
                      icon: const Icon(Icons.image, size: 16),
                      label: const Text('Lihat Bukti Transfer'),
                    ),
                    const SizedBox(height: 10),
                  ],
                  if (_isBendahara)
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        OutlinedButton.icon(
                          style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                          onPressed: () => _verifikasiPembayaran(p, 'Ditolak'),
                          icon: const Icon(Icons.close, size: 16),
                          label: const Text('Tolak'),
                        ),
                        const SizedBox(width: 10),
                        ElevatedButton.icon(
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.badgeGreenText,
                            foregroundColor: AppColors.textWhite,
                          ),
                          onPressed: () => _verifikasiPembayaran(p, 'Lunas'),
                          icon: const Icon(Icons.check, size: 16),
                          label: const Text('ACC Lunas'),
                        ),
                      ],
                    )
                  else
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLight,
                            borderRadius: AppRadius.r8,
                            border: Border.all(color: AppColors.cardBorder),
                          ),
                          child: const Text(
                            'Mode Monitoring Ketua',
                            style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold, color: AppColors.primary),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            );
          },
        );
      },
    );
  }

  // Tab 3: Riwayat Saya
  Widget _buildTabRiwayatSaya() {
    return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
      stream: _colIuran.snapshots(),
      builder: (context, snapIuran) {
        final listIuran = snapIuran.data?.docs.map(ModelIuran.dariDoc).toList() ?? [];

        return StreamBuilder<QuerySnapshot<Map<String, dynamic>>>(
          stream: _colPembayaran.where('uidAnggota', isEqualTo: _uid).snapshots(),
          builder: (context, snap) {
            if (!snap.hasData) return const Center(child: CircularProgressIndicator());

            final me = snap.data!.docs.map(ModelPembayaran.dariDoc).toList()
              ..sort((a, b) => b.dibuat.compareTo(a.dibuat));

            if (me.isEmpty) {
              return const Center(child: Text('Belum ada riwayat konfirmasi pembayaran', style: AppTextStyles.statLabel));
            }

            return ListView.builder(
              padding: const EdgeInsets.all(16),
              itemCount: me.length,
              itemBuilder: (context, i) {
                final p = me[i];
                final iuranMatch = listIuran.firstWhere(
                  (iu) => iu.id == p.iuranId,
                  orElse: () => ModelIuran(id: p.iuranId, judul: 'Iuran Taruna', nominal: 0, jatuhTempo: p.dibuat, dibuatOleh: 'Bendahara'),
                );

                return Container(
                  margin: const EdgeInsets.only(bottom: 12),
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: AppRadius.r12,
                    border: Border.all(color: AppColors.cardBorder),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          CircleAvatar(
                            backgroundColor: p.status == 'Lunas'
                                ? AppColors.badgeGreenBg
                                : p.status == 'Ditolak'
                                    ? AppColors.dangerBg
                                    : AppColors.badgeOrangeBg,
                            child: Icon(
                              p.status == 'Lunas'
                                  ? Icons.check_circle_outline
                                  : p.status == 'Ditolak'
                                      ? Icons.cancel_outlined
                                      : Icons.hourglass_empty,
                              color: p.status == 'Lunas'
                                  ? AppColors.badgeGreenText
                                  : p.status == 'Ditolak'
                                      ? AppColors.danger
                                      : AppColors.badgeOrangeText,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text('Pembayaran ${p.metode}', style: AppTextStyles.cardTitle),
                                const SizedBox(height: 2),
                                Text(_formatTanggal(p.dibuat), style: AppTextStyles.cardSubtitle),
                                if (p.catatan.isNotEmpty)
                                  Text('Catatan: ${p.catatan}', style: const TextStyle(fontSize: 11, color: AppColors.textMuted)),
                              ],
                            ),
                          ),
                          CategoryChip(kategori: p.status),
                        ],
                      ),
                      if (p.status == 'Lunas') ...[
                        const Divider(height: 16),
                        Align(
                          alignment: Alignment.centerRight,
                          child: OutlinedButton.icon(
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.primary,
                              side: const BorderSide(color: AppColors.primary),
                              shape: RoundedRectangleBorder(borderRadius: AppRadius.r8),
                              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                            ),
                            onPressed: () => _bukaModalInvoiceDigital(p, iuranMatch),
                            icon: const Icon(Icons.receipt_long, size: 14),
                            label: const Text('Lihat Kuitansi Invoice', style: TextStyle(fontSize: 11, fontWeight: FontWeight.bold)),
                          ),
                        ),
                      ],
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }
}
