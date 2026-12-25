# JSN Merchant

Aplikasi untuk toko / warung / restoran mitra Jasa Suruh Nagi: daftar toko, kelola menu,
buka/tutup toko, dan terima pesanan makanan dari pelanggan.

Langkah setup lengkap: lihat `docs/SETUP-MERCHANT.md` di folder utama.

```
cd "D:\JASA SURUH NAGI\app_merchant"
copy ..\app_mitra\config.json config.json
flutterfire configure --project=jasa-suruh-nagi-e1d9a --platforms=android --android-package-name=id.jasasuruhnagi.app_merchant
flutter pub get
flutter run --dart-define-from-file=config.json
```
