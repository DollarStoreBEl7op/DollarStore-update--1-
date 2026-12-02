-- =====================================================================
-- DOLLAR STORE — 02_make_admin.sql
-- يجعل حسابك أدمن. شغّله في Supabase → SQL Editor بعد أن:
--   1) تنشئ المستخدم من Supabase → Authentication → Users → Add user (مع تفعيل Auto Confirm User)
--      أو تسجّل من /register وتؤكد الإيميل
-- آمن: لا يعمل إلا إذا كان الحساب موجوداً وإيميله مؤكَّداً (حتى لا يستولي أحد
-- على صلاحية الأدمن بتسجيل الإيميل قبلك). يمكن إعادة تشغيله بلا ضرر.
-- =====================================================================
do $$
declare
  v_email text := 'asdhossamhassan11@gmail.com';
  v_id uuid;
  v_confirmed timestamptz;
begin
  select id, email_confirmed_at into v_id, v_confirmed
    from auth.users where lower(email) = lower(v_email);

  if v_id is null then
    raise exception 'لا يوجد حساب بهذا الإيميل بعد. سجّل من /register أولاً ثم أعد التشغيل. (No account for % yet.)', v_email;
  end if;
  if v_confirmed is null then
    raise exception 'الإيميل غير مؤكَّد. اضغط رابط التأكيد في بريدك ثم أعد التشغيل. (Email not confirmed yet.)';
  end if;

  update public.profiles set role = 'admin', status = 'active' where id = v_id;
  if not found then
    insert into public.profiles (id, display_name, full_name, role, status)
    values (v_id, 'Admin', 'Admin', 'admin', 'active');
  end if;

  raise notice 'تم: % أصبح أدمن (id=%). سجّل الدخول من /admin/login', v_email, v_id;
end $$;

-- للتحقق بعد التشغيل:
-- select p.id, u.email, p.role, p.status from public.profiles p join auth.users u on u.id = p.id where p.role = 'admin';
