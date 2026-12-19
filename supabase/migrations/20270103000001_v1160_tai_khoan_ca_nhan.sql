-- =====================================================================
-- v1.16.0 · Menu tài khoản góc phải: hồ sơ, ảnh đại diện, cài đặt hiển thị, đổi mật khẩu
--   profiles.avatar_path : ảnh trong bucket công khai "anh-dai-dien", đường dẫn <user_id>/<tên file>
--   profiles.ui_settings : cài đặt hiển thị theo tài khoản (đi theo người, máy nào cũng giống)
--       theme 'light'|'dark' · font 'nho'|'vua'|'lon' · home <đường dẫn trang> · menu_gon true|false
--   my_profile_save(p)  : MỌI nhân viên đang hoạt động tự sửa SĐT, ảnh, cài đặt hiển thị của CHÍNH MÌNH.
--   Họ tên, vai trò, chi nhánh vẫn chỉ Quản trị đổi ở trang Nhân sự (admin_save_user).
--   Đổi mật khẩu: giao diện gọi Supabase Auth (kiểm mật khẩu cũ trước), không cần hàm database.
-- =====================================================================
alter table public.profiles
  add column if not exists avatar_path text,
  add column if not exists ui_settings jsonb not null default '{}'::jsonb;
comment on column public.profiles.avatar_path is 'Ảnh đại diện trong bucket công khai "anh-dai-dien": <user_id>/<tên file> (v1.16)';
comment on column public.profiles.ui_settings is 'Cài đặt hiển thị: theme, font, home, menu_gon (v1.16)';

create or replace function public.my_profile_save(p jsonb)
returns void
language plpgsql security definer set search_path = ''
as $$
declare
  v_uid uuid := auth.uid();
  v_phone text := nullif(trim(p->>'phone'), '');
  v_avatar text := nullif(p->>'avatar_path', '');
  s jsonb := p->'ui_settings';
begin
  perform public.require_role('admin','manager','accountant','sales','technician','installer','marketing');

  if p ? 'phone' and v_phone is not null and v_phone !~ '^[0-9+ .()-]{8,20}$' then
    raise exception 'Số điện thoại không hợp lệ (8–20 chữ số).';
  end if;
  if p ? 'avatar_path' and v_avatar is not null and v_avatar not like v_uid::text || '/%' then
    raise exception 'Ảnh đại diện không hợp lệ.';
  end if;
  if p ? 'ui_settings' then
    if jsonb_typeof(s) is distinct from 'object' then
      raise exception 'Cài đặt hiển thị không hợp lệ.';
    end if;
    if coalesce(s->>'theme', 'light') not in ('light','dark')
       or coalesce(s->>'font', 'vua') not in ('nho','vua','lon')
       or coalesce(s->>'home', '') !~ '^[a-z0-9-]{0,40}$'
       or coalesce(jsonb_typeof(s->'menu_gon'), 'boolean') <> 'boolean' then
      raise exception 'Cài đặt hiển thị không hợp lệ.';
    end if;
    -- chỉ giữ 4 khoá đã biết
    s := jsonb_strip_nulls(jsonb_build_object('theme', s->'theme', 'font', s->'font', 'home', s->'home', 'menu_gon', s->'menu_gon'));
  end if;

  update public.profiles set
    phone       = case when p ? 'phone' then v_phone else phone end,
    avatar_path = case when p ? 'avatar_path' then v_avatar else avatar_path end,
    ui_settings = case when p ? 'ui_settings' then s else ui_settings end
  where id = v_uid;

  if p ? 'phone' or p ? 'avatar_path' then
    perform public.log_audit('self_update', 'profiles', v_uid::text, p - 'ui_settings');
  end if;
end $$;
revoke execute on function public.my_profile_save(jsonb) from public, anon;
grant execute on function public.my_profile_save(jsonb) to authenticated;

-- Ảnh đại diện: bucket CÔNG KHAI (tên file ngẫu nhiên). Mỗi người chỉ ghi / xoá trong thư mục của mình.
insert into storage.buckets(id, name, public) values ('anh-dai-dien', 'anh-dai-dien', true)
on conflict (id) do nothing;
drop policy if exists "đọc ảnh đại diện của mình" on storage.objects;
create policy "đọc ảnh đại diện của mình" on storage.objects for select to authenticated
  using (bucket_id = 'anh-dai-dien' and (storage.foldername(name))[1] = (select auth.uid())::text);
drop policy if exists "tải ảnh đại diện" on storage.objects;
create policy "tải ảnh đại diện" on storage.objects for insert to authenticated
  with check (bucket_id = 'anh-dai-dien' and (storage.foldername(name))[1] = (select auth.uid())::text
              and public.app_role() is not null);
drop policy if exists "xoá ảnh đại diện" on storage.objects;
create policy "xoá ảnh đại diện" on storage.objects for delete to authenticated
  using (bucket_id = 'anh-dai-dien' and (storage.foldername(name))[1] = (select auth.uid())::text);
