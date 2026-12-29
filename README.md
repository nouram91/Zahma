# زحمة (Zahma)

تطبيق آيباد لإدارة طابور الطلبات بالكاشير (SwiftUI، عربي من اليمين لليسار) مع صفحة ويب للعميل تتحدث لحالها، مرتبط بـ **Supabase**.

## المميزات
- زر **«التالي»** ينشئ طلب برقم يومي متسلسل (بتوقيت الرياض `Asia/Riyadh` وبدون تكرار حتى لو ضغط أكثر من كاشير بنفس اللحظة) ورمز عشوائي آمن.
- عرض **QR كبير** يفتح صفحة حالة الطلب للعميل، وزر **«عرض QR»** لكل طلب.
- ضغطة على الطلب تحوله إلى **«جاهز»**، وضغطة ثانية تحوله إلى **«تم التسليم»**، مع زر **«تراجع»**.
- تسجيل دخول للكاشير (Supabase Auth)، وما أحد يقدر ينشئ أو يعدّل أي طلب بدون دخول.
- العميل **ما يقرأ جدول الطلبات أبداً**: صفحة الويب تنادي دالة RPC اسمها `get_order_status_by_token` ترجّع **رقم الطلب وحالته فقط**.
- إذا انقطع الإنترنت، يطلع خطأ واضح **وما ينعرض QR**.
- ما نرفع أي مفتاح سري على GitHub (ملفات الإعدادات الحقيقية محمية في `.gitignore`).

## هيكل المشروع
- `.Zahma/` — مشروع Xcode (تطبيق الآيباد SwiftUI).
- `supabase/schema.sql` — جداول قاعدة البيانات، العداد اليومي، سياسات RLS، ودوال RPC.
- `web/` — صفحة العميل (HTML / CSS / JS) جاهزة للنشر على GitHub Pages أو Netlify أو Vercel.

## خطوات التشغيل
1. **إعداد Supabase:**
   - افتح مشروعك في [Supabase Dashboard](https://supabase.com/dashboard).
   - ادخل **SQL Editor** ← **New query** والصق محتوى ملف `supabase/schema.sql` وشغّله.
   - ادخل **Authentication** ← **Providers** ← **Email** وطفي خيار **Allow new users to sign up**.
   - ادخل **Authentication** ← **Users** ← **Add user** وأنشئ حساب الكاشير (إيميل + كلمة مرور قوية).
   - انسخ من **Project Settings** ← **API**:
     - `Project URL`
     - المفتاح العام `anon` / `publishable` (**لا تنسخ `service_role` أبداً!**).

2. **إعداد تطبيق الآيباد:**
   - انسخ `.Zahma/Zahma/Config.example.plist` وسمّ النسخة `.Zahma/Zahma/Config.plist`.
   - عبّي القيم: `SUPABASE_URL` و `SUPABASE_ANON_KEY` و `ORDER_PAGE_BASE_URL`.
   - افتح `.Zahma/Zahma.xcodeproj` في Xcode وشغّل على محاكي iPad.

3. **إعداد صفحة العميل (`web/`):**
   - انسخ `web/config.example.js` وسمّ النسخة `web/config.js`.
   - عبّي `SUPABASE_URL` و `SUPABASE_ANON_KEY` (نفس المفتاح العام فقط).
   - انشر مجلد `web/` على استضافة مواقع ثابتة (مثل GitHub Pages أو Netlify أو Cloudflare Pages).
