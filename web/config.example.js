// انسخ هذا الملف باسم config.js داخل مجلد web/ (ولا تحط فيه أبداً service_role key!)
// ملاحظة: في GitHub Pages، لأن الموقع عام، رابط المشروع ومفتاح anon/publishable مصممين
// يكونون عامين ومحميين بسياسات RLS ودالة RPC فقط (لا يقدر العميل يقرأ الجدول مباشرة).
window.ZAHMA_CONFIG = {
  SUPABASE_URL: "https://YOUR_PROJECT_REF.supabase.co",
  SUPABASE_ANON_KEY: "YOUR_SUPABASE_ANON_OR_PUBLISHABLE_KEY",
  POLL_INTERVAL_MS: 4000,
};
