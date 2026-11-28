# <img src="assets/shir-o-khorshid.svg" width="40" alt="شیر و خورشید" valign="middle"> Windows Desktop Cleaner — تمیزکار دسکتاپ ویندوز

[![CI](https://github.com/pixel24-0/windows-desktop-cleaner/actions/workflows/ci.yml/badge.svg)](https://github.com/pixel24-0/windows-desktop-cleaner/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-3fb950.svg)](LICENSE)
[![Version](https://img.shields.io/badge/version-1.1.0-5391fe.svg)](https://github.com/pixel24-0/windows-desktop-cleaner/releases)
[![Platform](https://img.shields.io/badge/platform-Windows%2010%20%2F%2011-blue.svg)](#نصب)
[![PS](https://img.shields.io/badge/PowerShell-5.1%20%2F%207-5391fe.svg)](#نصب)

**ابزار یک‌کلیکی تمیز کردن و مدیریت فایل‌های دسکتاپ برای ویندوز ۱۰ و ۱۱ (همه‌ی نسخه‌ها، از 1507 تا 24H2).** هفت کار واقعی در یک فایل PowerShell — بدون هیچ وابستگی خارجی، آفلاین کار می‌کنه، با حالت پیش‌نمایش (Dry-Run) و قابلیت کامل Undo:

```
   ORGANIZE   مرتب‌سازی دسکتاپ + دانلودها بر اساس نوع فایل (عکس، ویدیو، سند،
              آرشیو، نصب‌کننده، کد، فونت…) — شورتکات‌ها سر جاشون می‌مونن،
              اسم تکراری خودکار تغییر می‌کنه، همه‌چیز لاگ می‌شه و قابل بازگشته

   CLEAN      پاکسازی امن فایل‌های زائد: Temp کاربر، کش تصاویر کوچک، کش وب،
              فایل‌های کرش، Recycle Bin، کش DNS، کش مرورگرها (فقط وقتی
              مرورگر بسته‌ست) + پاکسازی عمیق سیستمی (کش Windows Update،
              گزارش‌های خطا، لاگ‌های CBS) با توقف و اجرای صحیح سرویس‌ها

   MANAGE     گزارش بزرگ‌ترین فایل‌ها، یافتن فایل‌های تکراری واقعی (هش MD5)،
              پاکسازی پوشه‌های خالی — اول گزارش، هیچ‌چیز بدون اطلاع شما پاک نمی‌شه
              (فایل‌های ≥ ۱ مگابایت برای سرعت بیشتر؛ با `-MinDupMB 0` همه‌چیز)

   REPORT     نمای کلی فضای هر درایو + ۱۲ پوشه‌ی بزرگ پروفایل شما
              (شامل AppData) + لیست برنامه‌های استارتاپ — فقط گزارش،
              بدون هیچ تغییری

   PRIVACY    پاک‌سازی یک‌دستی فایل‌های اخیر و Jump List ها و staging
              سی‌دی — فقط فایل، رجیستری هیچ‌وقت باز نمی‌شه

   TASK       نصب/حذف Task هفتگی با یک دستور — دوشنبه‌ها ساعت ۱۲ با
              اکانت خودتون اجرا می‌شه (بدون ادمین) و کل روتین رو می‌چرخونه
```

> 🇬🇧 نسخه انگلیسی: [README.md](README.md)

## نصب

```bat
git clone https://github.com/pixel24-0/windows-desktop-cleaner.git
cd windows-desktop-cleaner
```

بعد **روی `Run-Cleaner.bat` راست‌کلیک → Run as administrator** — یا دابل‌کلیک کنید و خودش براتون پنجره‌ی UAC باز می‌کنه. همین! نه نصب می‌خواد نه اینترنت؛ از فلش هم اجرا می‌شه.

### اجرا با دستور (برای اتوماسیون و زمان‌بندی خودکار Task Scheduler)

```bat
Run-Cleaner.bat                       منوی تعاملی
Run-Cleaner.bat -All -DryRun          پیش‌نمایش همه‌چیز، بدون هیچ تغییری
Run-Cleaner.bat -Organize             مرتب‌سازی دسکتاپ + دانلودها همین حالا
Run-Cleaner.bat -Clean -Deep          پاکسازی کاربر + سیستمی (نیاز به ادمین)
Run-Cleaner.bat -Manage               فایل‌های بزرگ / تکراری / پوشه‌های خالی
powershell -File DesktopCleaner.ps1 -Undo        بازگرداندن آخرین مرتب‌سازی
Run-Cleaner.bat -Weekly -NoPause      روتین زمان‌بندی‌شده: organize + clean + privacy + گزارش
Run-Cleaner.bat -Space -Startup       گزارش فضا و برنامه‌های استارتاپ
Run-Cleaner.bat -Privacy              پاک‌سازی فایل‌های اخیر و Jump List ها
powershell -File DesktopCleaner.ps1 -InstallTask            نصب Task هفتگی خودکار
powershell -File DesktopCleaner.ps1 -Deep -Checkpoint       پاکسازی عمیق + نقطه‌ی بازیابی
```

یا مستقیم:

```powershell
powershell -ExecutionPolicy Bypass -File .\DesktopCleaner.ps1 -All
```

## چطور کار می‌کنه — سه حالت

### ۱️⃣ مرتب‌سازی دسکتاپ (Organize)

اسکریپت دسکتاپ شما و دسکتاپ عمومی رو اسکن می‌کنه و **هر فایل رو با پسوندش** توی پوشه‌ی دسته‌ی خودش می‌ذاره. شورتکات‌ها (`.lnk`) و فایل‌های سیستمی مثل `desktop.ini` هیچ‌وقت جابه‌جا نمی‌شن. اگه فایلی همنام توی مقصد باشه، خودکار به `اسم (2).ext` تغییر می‌کنه — هیچ‌وقت بازنویسی (overwrite) نمی‌کنه.

| پوشه | پسوندها |
|---|---|
| `Images` | jpg jpeg png gif bmp webp svg ico heic psd … |
| `Videos` | mp4 mkv avi mov wmv flv webm … |
| `Music` | mp3 wav flac aac ogg m4a opus … |
| `Documents` | pdf doc docx xls xlsx ppt pptx txt rtf md csv … |
| `Archives` | zip rar 7z tar gz iso cab |
| `Installers` | exe msi msix appx bat cmd ps1 |
| `Code` | py js ts html css java c cpp cs go rs php sql json xml … |
| `Fonts` | ttf otf woff woff2 |
| `Other` | هر چیز ناشناخته |

دانلودهای قدیمی‌تر از N روز (پیش‌فرض ۹۰، با `-OlderThan 30` عوضش کنید) به `Downloads\Archive_<سال-ماه>\<دسته>` می‌رن. پسوندها و استثناها توی `config.json` قابل تغییرن.

### ۲️⃣ پاکسازی فایل‌های زائد (Clean)

**سطح کاربر** (بدون نیاز به ادمین):
- فایل‌های Temp کاربر و LocalAppData
- کش تصاویر کوچک (Thumbnail) — بعدش خود اکسپلورر دوباره می‌سازدشون
- کش INet/Web، فایل‌های کرش دامپ، TempState اپ‌های UWP
- خالی کردن سبد بازیافت + کش DNS

**سطح سیستم (Deep، فقط با ادمین):**
- Temp خود ویندوز، کش دانلود **Windows Update** (اول سرویس‌ها متوقف، بعد پاکسازی، بعد اجرای دوباره — مثل Disk Cleanup خود مایکروسافت)
- گزارش‌های Windows Error Reporting، لاگ‌های CBS، مینی‌دامپ‌ها

**کش مرورگرها** فقط وقتی پاک می‌شه که اون مرورگر در حال اجرا نباشه (سشن شما خراب نمی‌شه).

### ۳️⃣ مدیریت فایل‌ها (Manage)

- **گزارش بزرگ‌ترین فایل‌ها**: ۲۰ فایل بالای ۱۰۰ مگابایت توی Desktop/Documents/Downloads/Videos/Pictures
- **یافتن فایل تکراری**: اول بر اساس سایز گروه‌بندی (فایل‌های ≥ ۱ مگابایت)، بعد هش MD5 واقعی — یعنی بدون هیچ مثبت کاذبی. فقط گزارش می‌ده، خودش پاک نمی‌کنه
- **پوشه‌های خالی**: دسکتاپ و دانلودها اسکن و پاک می‌شن

### ۴️⃣ گزارش‌ها و ابزارهای تازه (نسخه‌ی 1.1)

- **گزارش فضا (`-Space`)**: مصرف هر درایو به‌صورت درصدی + ۱۲ پوشه‌ی بزرگ پروفایل شما — ببینید دقیقاً چی داره جا می‌خوره
- **گزارش استارتاپ (`-Startup`)**: همه‌ی برنامه‌های auto-start از کلیدهای Run و پوشه‌ی Startup — با یادآوری غیرفعال‌سازی از Task Manager
- **پاک‌سازی Privacy (`-Privacy`)**: فایل‌های اخیر، Jump List ها و پوشه‌ی staging سی‌دی — فقط فایل‌های زائد، بدون رجیستری
- **Task هفتگی خودکار (`-InstallTask` / `-RemoveTask`)**: یک Task زمان‌بندی‌شده می‌سازه که هر دوشنبه ساعت ۱۲ روتین `-Weekly` رو با اکانت خودتون اجرا می‌کنه — بدون نیاز به ادمین؛ زمانش رو از taskschd.msc عوض کنید
- **نقطه‌ی بازیابی (`-Checkpoint`)**: قبل از پاکسازی عمیق، اختیاری یک System Restore Point ساخته می‌شه
- **دوباره‌یاب سریع‌تر**: تکراری‌ها فقط روی فایل‌های ≥ ۱ مگابایت چک می‌شن — هش MD5 فقط جایی که واقعاً لازمه
- **فضای آزادشده در خلاصه**: آخر هر اجرا می‌بینید هر مرحله چند بایت آزاد کرده و فضای خالی درایو سیستم چقدر رشد کرده
- **config.json واقعاً لود می‌شه**: استثناها و آستانه‌ها از کنار اسکریپت خونده می‌شن — پارامترهای خط فرمان همیشه برنده‌ان

## مدل امنیت (مهم)

- **اول پیش‌نمایش**: `-DryRun` یا گزینه‌ی ۱۰ منو — هر چیزی که *قراره* انجام بشه رو چاپ می‌کنه و ذره‌ای تغییر نمی‌ده
- **همه‌چیز قابل بازگشت**: هر جابه‌جایی توی مانیفست Undo ذخیره می‌شه (`%LOCALAPPDATA%\DesktopCleaner\undo\`)؛ با `-Undo` همه‌ی فایل‌ها دقیقاً سر جاشون برمی‌گردن و پوشه‌های دسته‌ی خالی هم حذف می‌شن
- **حذف فقط در لیست سفید**: مسیرهای پاکسازی توی خود اسکریپت هاردکد شدن — اسکریپت هیچ‌وقت به‌صورت عمومی `C:\Windows` یا Program Files رو نمی‌گرده، رجیستری دست نمی‌زنه، سندتون رو پاک نمی‌کنه
- **فایل‌های قفل‌شده نادیده گرفته می‌شن** (نه اینکه با Force پاک بشن) — همه‌چیز با try/catch و لاگ امنه
- **هیچ‌وقت overwrite نمی‌کنه** — اسم تکراری خودکار تغییر می‌کنه
- **نقطه‌ی بازیابی اختیاری**: با `-Checkpoint` قبل از پاکسازی عمیق یک System Restore Point ساخته می‌شه
- **حساب‌داری فضای آزادشده**: خلاصه‌ی آخر نشون می‌ده هر مرحله چند بایت آزاد کرده و فضای خالی درایو سیستم چقدر زیاد شده
- همه‌ی عملیات لاگ می‌شن: `%LOCALAPPDATA%\DesktopCleaner\logs\session_*.log`

## نیازهای سیستم

- ویندوز ۱۰ (هر بیلدی از 1507 به بعد) یا ویندوز ۱۱ (هر نسخه‌ای) — x64 و ARM64
- PowerShell 5.1 (داخل خود ویندوز هست) یا PowerShell 7+ — خودکار تشخیص می‌ده
- دسترسی ادمین فقط برای مرحله‌ی Deep Clean؛ بقیه با سطح کاربر کار می‌کنه

## سوالات پرتکرار

**فایل‌هام پاک می‌شن؟** مرتب‌سازی هیچی رو پاک نمی‌کنه، فقط جابه‌جا می‌کنه (و Undo داره). پاکسازی فقط مسیرهای زائد مشخص (temp و کش) رو پاک می‌کنه.

**کاش Windows.old رو پاک کنه؟** عمداً نه — حذف Windows.old با ابزار خود ویندوز (Storage Sense / Disk Cleanup) امن‌تره و این ابزار به‌جاش گزارش می‌ده تا خودتون تصمیم بگیرید.

**بعد از مرتب‌سازی پشیمون شدم؟** `powershell -File DesktopCleaner.ps1 -Undo` — همه‌چیز برمی‌گرده.

**چطور توی Task Scheduler بذارمش؟** خودکارش با یک دستور: `powershell -File DesktopCleaner.ps1 -InstallTask` — تسکی هفتگی (دوشنبه ۱۲:۰۰) می‌سازه که `-Weekly` رو با اکانت خودتون اجرا می‌کنه؛ حذفش با `-RemoveTask`. دستی هم می‌خواید: تسکی بسازید که `DesktopCleaner.ps1 -Weekly -NoPause` رو اجرا کنه؛ لاگش توی پوشه‌ی logs می‌مونه.

## تست‌شده

* CI روی هر push کل اسکریپت رو با **پارسر AST پاورشل** کامپایل می‌کنه (هر خطای سینتکس قبل از رسیدن به ویندوزتون گیر می‌افته)
* PSScriptAnalyzer با قوانین PSRecommended
* تست‌های منطقی (نگاشت دسته‌ها، تغییر نام تداخل، مانیفست Undo) زیر pwsh روی Ubuntu

## مجوز

MIT — [LICENSE](LICENSE). پروژه: **Windows Desktop Cleaner**.
