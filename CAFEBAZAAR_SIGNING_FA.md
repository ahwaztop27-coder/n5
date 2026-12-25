# امضای انتشار کافه‌بازار

کلید انتشار و رمزهای آن عمداً داخل ZIP قرار داده نشده‌اند. این کار امنیتی است.

## ساخت کلید (فقط یک‌بار در ویندوز)

در پوشه‌ای امن خارج از پروژه اجرا کنید:

```powershell
keytool -genkeypair -v -keystore hajipour-upload-key.jks -keyalg RSA -keysize 2048 -validity 10000 -alias hajipour
```

رمز قوی انتخاب کنید و فایل JKS و رمزها را در چند محل امن پشتیبان‌گیری کنید. فایل JKS را در Git یا ZIP عمومی قرار ندهید.

## تنظیم GitHub

برای تبدیل فایل JKS به متن Base64 در PowerShell:

```powershell
[Convert]::ToBase64String([IO.File]::ReadAllBytes('.\hajipour-upload-key.jks')) | Set-Content -NoNewline keystore-base64.txt
```

در GitHub → مخزن پروژه → Settings → Secrets and variables → Actions چهار Secret بسازید: `KEYSTORE_BASE64` (محتوای فایل Base64)، `KEYSTORE_PASSWORD` (رمز فایل)، `KEY_ALIAS` (در دستور بالا `hajipour`) و `KEY_PASSWORD` (رمز کلید). سپس گردش‌کار Build Android APK را اجرا کنید. اگر Secretها تنظیم نشده باشند، ساخت متوقف می‌شود و APK دیباگ تولید نمی‌شود.

**مهم:** برای تمام نسخه‌های بعدی همین برنامه باید دقیقاً از همین JKS استفاده شود. گم‌شدن کلید یا رمزها ممکن است انتشار به‌روزرسانی با امضای قبلی را غیرممکن کند.
