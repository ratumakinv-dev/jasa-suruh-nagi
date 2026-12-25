import 'package:flutter/material.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:material_symbols_icons/symbols.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// Hapus akun (wajib Google Play): konfirmasi dengan mengetik HAPUS,
/// lalu Edge Function "hapus-akun" mengosongkan data pribadi dan menghapus akun login.
/// [sebelum] dijalankan sebelum menghapus (mis. mematikan layanan lokasi mitra).
Future<void> konfirmasiHapusAkun(BuildContext context, {Future<void> Function()? sebelum}) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (_) => const _DialogHapus(),
  );
  if (ok != true || !context.mounted) return;

  final pesan = ScaffoldMessenger.of(context);
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const PopScope(
      canPop: false,
      child: AlertDialog(
        content: Row(children: [
          CircularProgressIndicator(),
          SizedBox(width: 18),
          Expanded(child: Text('Menghapus akun…')),
        ]),
      ),
    ),
  );

  final supabase = Supabase.instance.client;
  String? galat;
  try {
    if (sebelum != null) await sebelum();
    await supabase.functions.invoke('hapus-akun', method: HttpMethod.post);
  } on FunctionException catch (e) {
    final d = e.details;
    galat = (d is Map && d['galat'] is String) ? d['galat'] as String : 'Gagal menghapus akun (${e.status}).';
  } catch (e) {
    galat = 'Gagal menghapus akun: $e';
  }

  if (context.mounted) Navigator.of(context, rootNavigator: true).pop(); // tutup "Menghapus akun…"

  if (galat != null) {
    pesan.showSnackBar(SnackBar(content: Text(galat), duration: const Duration(seconds: 6)));
    return;
  }

  try {
    await GoogleSignIn.instance.signOut();
  } catch (_) {}
  try {
    await supabase.auth.signOut(scope: SignOutScope.local);
  } catch (_) {}
  if (context.mounted) Navigator.of(context).popUntil((r) => r.isFirst);
  pesan.showSnackBar(const SnackBar(content: Text('Akun Anda sudah dihapus. Terima kasih telah memakai JSN.')));
}

class _DialogHapus extends StatefulWidget {
  const _DialogHapus();

  @override
  State<_DialogHapus> createState() => _DialogHapusState();
}

class _DialogHapusState extends State<_DialogHapus> {
  final _ketik = TextEditingController();

  @override
  void dispose() {
    _ketik.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final siap = _ketik.text.trim().toUpperCase() == 'HAPUS';
    return AlertDialog(
      icon: const Icon(Symbols.person_remove_rounded, color: Color(0xFFD64545), size: 36, fill: 1),
      title: const Text('Hapus akun?'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Nama, nomor HP, foto, dan dokumen Anda akan dihapus, dan Anda tidak bisa login lagi '
            'dengan akun ini. Riwayat order disimpan tanpa nama untuk laporan. '
            'Tindakan ini tidak bisa dibatalkan.',
          ),
          const SizedBox(height: 14),
          const Text('Ketik HAPUS untuk melanjutkan:', style: TextStyle(fontWeight: FontWeight.w600)),
          const SizedBox(height: 6),
          TextField(
            controller: _ketik,
            autofocus: true,
            textCapitalization: TextCapitalization.characters,
            decoration: const InputDecoration(hintText: 'HAPUS'),
            onChanged: (_) => setState(() {}),
          ),
        ],
      ),
      actions: [
        TextButton(onPressed: () => Navigator.pop(context, false), child: const Text('Batal')),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: const Color(0xFFD64545)),
          onPressed: siap ? () => Navigator.pop(context, true) : null,
          child: const Text('Hapus akun'),
        ),
      ],
    );
  }
}
