# DOLLAR STORE — الحزمة النهائية (ملف واحد)

## محتويات الحزمة
| المجلد | الغرض | يُرفع على GitHub؟ |
|---|---|---|
| `site/` | الموقع كاملاً: **كل ملفاتك الأصلية (116 ملفاً) كما هي** + ملفات الربط مع Supabase | **نعم** — ارفع **محتويات** المجلد (وليس المجلد نفسه) إلى جذر الريبو |
| `backend-supabase/` | سكربتات قاعدة البيانات + دالتا Edge | **لا** — تُنفَّذ داخل Supabase فقط |
| `_ORIGINALS/` | نسخة احتياطية من الملفين الأصليين اللذين تم تعديلهما | لا |

الفرق عن ملفك الأصلي (تم التحقق بـ `diff`): تعديل ملفين فقط (`index.html` بإضافة سطر واحد، و`assets/supabase-BtIX_baO.js`) + إضافة ملفين جديدين (`config.js`, `ds-check.html`). باقي الملفات مطابقة حرفياً.

## الخطوات (بالترتيب)
1. **افتح `site/config.js`** وغيّر القيمتين فقط (من Supabase → Project Settings → API):
   - `supabaseUrl` ← الـ **Project URL** (مثال: `https://abcdxyz.supabase.co`)
   - `supabaseAnonKey` ← مفتاح **anon** أو **publishable**. **ممنوع** مفتاح `service_role` أو `secret`.
2. ارفع **كل محتويات** `site/` إلى جذر الريبو (بجانب `index.html` القديم) واستبدل عند السؤال. **مهم:** ملف `supabase-BtIX_baO.js` يجب أن يكون داخل مجلد `assets/` — وليس في الجذر.
3. في Supabase → Authentication → URL Configuration:
   - Site URL: `https://dollarstorebel7op.github.io/Dollar-Store/`
   - Redirect URLs: أضف `https://dollarstorebel7op.github.io/Dollar-Store/reset-password`
4. في Supabase → SQL Editor: شغّل `backend-supabase/00_AUDIT_readonly.sql` (للقراءة فقط) ثم `01_additive_auth.sql` (إضافات فقط، لا يحذف ولا يستبدل شيئاً). ثم `02_make_admin.sql` لاحقاً في الخطوة 7.
5. دوال Edge: نفّذ `supabase functions list` — انشر **فقط** ما ليس منشوراً: `supabase functions deploy username-login` و`supabase functions deploy change-password`.
6. انتظر دقيقتين ثم افتح: `https://dollarstorebel7op.github.io/Dollar-Store/ds-check.html` — يفحص كل خطوة ويخبرك بالحل لأول ✘. بعد ظهور ✔ للجميع اعمل تحديثاً كاملاً للصفحة `Ctrl+Shift+R`.
7. **حساب الأدمن** (`dollartmsa711@mystore.com`):
   - شغّل `01_additive_auth.sql` أولاً، ثم أنشئ المستخدم من Supabase → Authentication → Users → **Add user** → *Create new user*: اكتب الإيميل وكلمة مرور قوية (غير التي كتبتها في الشات) وفعّل **Auto Confirm User**.
   - شغّل `backend-supabase/02_make_admin.sql` (يرقّي الحساب لأدمن فقط لو موجود ومؤكَّد).
   - ادخل من `/admin/login`.
   - لا تشغّل `site/BACKEND-SETUP.sql` الآن (ليس مطلوباً للدخول وقد يفشل لو جداول orders/vip_partners غير موجودة؛ وهو يرقّي إيميلاً آخر).

## ملاحظات صريحة
- لم أستطع اختبار الموقع على Supabase حقيقي (لا يوجد إنترنت في بيئتي). اختبرت محلياً: صياغة كل ملفات JS (85 ملفاً)، سلامة الروابط والاستيراد، وكل حالات تشغيل العميل (قيم ناقصة / نموذجية / مفتاح سري / مكتبة محجوبة / نجاح).
- `ds-check.html` أداة تشخيص فقط — يمكن حذفه لاحقاً.
- لوحات البائع والأدمن تعتمد على 24 دالة في قاعدة بياناتك؛ نتيجة `00_AUDIT_readonly.sql` ستُظهر أي دالة ناقصة (MISSING).
- الدفع غير مفعّل (لا يوجد مزوّد دفع متصل).
