import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class LayananMidtrans {
  static const String _endpointUrl =
      'https://karangkita-pay.karangkitakel4.workers.dev/buat-transaksi';
  static const String _endpointDonasiUrl =
      'https://karangkita-pay.karangkitakel4.workers.dev/buat-donasi';

  /// Memanggil Cloudflare Worker untuk membuat transaksi Midtrans.
  /// Mengembalikan [redirectUrl] untuk dibuka oleh `url_launcher`.
  static Future<String> buatTransaksi(String iuranId, String nama) async {
    final user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      throw Exception('Pengguna belum terautentikasi');
    }

    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw Exception('Gagal mendapatkan token autentikasi');
    }

    try {
      final response = await http
          .post(
            Uri.parse(_endpointUrl),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'iuranId': iuranId,
              'nama': nama,
            }),
          )
          .timeout(const Duration(seconds: 20));

      final dynamic bodyJson = jsonDecode(response.body);

      if (response.statusCode == 200) {
        if (bodyJson is Map<String, dynamic>) {
          final redirectUrl = bodyJson['redirectUrl'] as String?;
          if (redirectUrl != null && redirectUrl.isNotEmpty) {
            return redirectUrl;
          }
        }
        throw Exception('Gagal terhubung ke server pembayaran');
      } else {
        if (bodyJson is Map<String, dynamic>) {
          final errorMsg = bodyJson['error'] as String?;
          if (errorMsg != null && errorMsg.isNotEmpty) {
            throw Exception(errorMsg);
          }
        }
        throw Exception('Gagal terhubung ke server pembayaran');
      }
    } on TimeoutException {
      throw Exception('Gagal terhubung ke server pembayaran');
    } on http.ClientException {
      throw Exception('Gagal terhubung ke server pembayaran');
    } catch (e) {
      if (e is Exception) {
        rethrow;
      }
      throw Exception('Gagal terhubung ke server pembayaran');
    }
  }

  /// Memanggil Cloudflare Worker untuk membuat donasi patungan Midtrans.
  /// Mengembalikan [redirectUrl] untuk dibuka oleh `url_launcher`.
  static Future<String> buatDonasi(
      String patunganId, int nominal, String nama) async {
    var user = FirebaseAuth.instance.currentUser;
    if (user == null) {
      try {
        final cred = await FirebaseAuth.instance.signInAnonymously();
        user = cred.user;
      } catch (e) {
        throw Exception('Gagal masuk secara anonim: $e');
      }
    }

    if (user == null) {
      throw Exception('Pengguna belum terautentikasi');
    }

    final token = await user.getIdToken();
    if (token == null || token.isEmpty) {
      throw Exception('Gagal mendapatkan token autentikasi');
    }

    try {
      final response = await http
          .post(
            Uri.parse(_endpointDonasiUrl),
            headers: {
              'Authorization': 'Bearer $token',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({
              'patunganId': patunganId,
              'nominal': nominal,
              'nama': nama.trim().isEmpty ? 'Tamu' : nama.trim(),
            }),
          )
          .timeout(const Duration(seconds: 20));

      final dynamic bodyJson = jsonDecode(response.body);

      if (response.statusCode == 200) {
        if (bodyJson is Map<String, dynamic>) {
          final redirectUrl = bodyJson['redirectUrl'] as String?;
          if (redirectUrl != null && redirectUrl.isNotEmpty) {
            return redirectUrl;
          }
        }
        throw Exception('Gagal terhubung ke server pembayaran');
      } else {
        if (bodyJson is Map<String, dynamic>) {
          final errorMsg = bodyJson['error'] as String?;
          if (errorMsg != null && errorMsg.isNotEmpty) {
            throw Exception(errorMsg);
          }
        }
        throw Exception('Gagal terhubung ke server pembayaran');
      }
    } on TimeoutException {
      throw Exception('Gagal terhubung ke server pembayaran');
    } on http.ClientException {
      throw Exception('Gagal terhubung ke server pembayaran');
    } catch (e) {
      if (e is Exception) {
        rethrow;
      }
      throw Exception('Gagal terhubung ke server pembayaran');
    }
  }
}
