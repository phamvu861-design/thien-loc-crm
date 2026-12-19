-- KIỂM THỬ: người đã đăng nhập (authenticated) và khách (anon) KHÔNG gọi được hàm nội bộ.
-- Chạy SAU migration 20261218000001. Toàn bộ trong begin ... rollback.
-- Kết quả mong đợi: 'TẤT CẢ KIỂM THỬ HÀM NỘI BỘ ĐẠT'.
begin;
insert into public.branches(id, code, name) values ('10000000-0000-0000-0000-0000000000f1', 'TF1', 'Test CN F1');
insert into auth.users(id, email) values ('00000000-0000-0000-0000-0000000000f0', 'admin-f@test.local');
update public.profiles set role = 'admin' where id = '00000000-0000-0000-0000-0000000000f0';

-- 1. Không vai trò nào phía trình duyệt có quyền EXECUTE trên hàm nội bộ
do $$
declare f text; r text;
begin
  foreach f in array array['public.log_audit(text,text,text,jsonb)', 'public.next_doc_code(text,date)', 'public.stock_qty(uuid,uuid)',
                           'public.require_role(text[])', 'public.require_branch(uuid)', 'public.handle_new_user()',
                           'public.touch_updated_at()', 'public.set_customer_stage_internal(uuid,text,text)',
                           'public.regen_maintenance(uuid)', 'public.sole_branch_id()', 'public.product_spec_line(uuid)'] loop
    foreach r in array array['anon', 'authenticated'] loop
      if has_function_privilege(r, f, 'execute') then
        raise exception 'LỖI KIỂM THỬ: % gọi được hàm nội bộ %', r, f;
      end if;
    end loop;
  end loop;
end $$;

-- 2. Gọi thử bằng quản trị (authenticated): bị chặn
select set_config('request.jwt.claims', '{"sub":"00000000-0000-0000-0000-0000000000f0","role":"authenticated"}', true);
set local role authenticated;
do $$
declare c text; ok boolean;
begin
  foreach c in array array[
    'select public.log_audit(''x'', ''y'', ''z'', ''{}''::jsonb)',
    'select public.next_doc_code(''DH'', current_date)',
    'select public.stock_qty(gen_random_uuid(), gen_random_uuid())',
    'select public.require_role(''admin'')'] loop
    ok := false;
    begin execute c; exception when insufficient_privilege then ok := true; end;
    if not ok then raise exception 'LỖI KIỂM THỬ: authenticated chạy được: %', c; end if;
  end loop;
end $$;

-- 3. RPC vẫn dùng được hàm nội bộ bên trong (ghi kho → stock_qty, log_audit, next_doc_code)
do $$
declare v_p uuid;
begin
  v_p := public.product_save('{"sku":"TEST-NB-1","name":"SP thử hàm nội bộ","unit":"cái","price":1000}'::jsonb);
  perform public.stock_move(jsonb_build_object('branch_id', '10000000-0000-0000-0000-0000000000f1', 'kind', 'in',
    'items', jsonb_build_array(jsonb_build_object('product_id', v_p, 'qty', 5))));
  if (select qty from public.stock_levels where product_id = v_p and branch_id = '10000000-0000-0000-0000-0000000000f1') <> 5 then
    raise exception 'LỖI KIỂM THỬ: RPC nhập kho hỏng sau khi thu hồi quyền';
  end if;
end $$;

-- 4. Chốt chặn cho sau này: anon không gọi được hàm nào; authenticated chỉ gọi được đúng danh sách RPC dưới đây.
--    Thêm RPC mới cho giao diện thì thêm tên vào danh sách; hàm nội bộ thì revoke cả authenticated.
reset role;
do $$
declare v_la text;
begin
  select string_agg(p.oid::regprocedure::text, ', ') into v_la from pg_proc p
  where p.pronamespace = 'public'::regnamespace and has_function_privilege('anon', p.oid, 'execute');
  if v_la is not null then raise exception 'LỖI KIỂM THỬ: anon gọi được: %', v_la; end if;
  select string_agg(p.oid::regprocedure::text, ', ') into v_la from pg_proc p
  where p.pronamespace = 'public'::regnamespace and has_function_privilege('authenticated', p.oid, 'execute')
    and p.proname not in ('app_role', 'is_active_user', 'can_see_branch', 'branch_save', 'admin_save_user',
      'customer_save', 'customer_set_stage', 'product_save', 'stock_move', 'create_order', 'add_payment', 'cancel_order',
      'dashboard_summary', 'quote_save', 'quote_set_status', 'contract_create', 'contract_update',
      'maintenance_done', 'maintenance_assign',
      -- v1.2–v1.9 (chép từ T&T CRM)
      'quote_submit', 'quote_review', 'contract_submit', 'contract_review', 'contract_sign', 'contract_delete_draft',
      'delivery_create', 'delivery_set_serials', 'delivery_delete', 'acceptance_save', 'payment_request_create', 'vat_invoice_save',
      'fund_save', 'fund_transfer', 'finance_settings_save', 'partner_save', 'purchase_create', 'purchase_void',
      'commission_save', 'commission_delete', 'install_save', 'expense_create', 'expense_void', 'contract_profit', 'admin_user_emails', 'my_profile_save', 'task_save', 'task_set_status', 'is_my_member', 'can_work_install', 'can_see_install', 'install_schedule', 'install_step_done', 'ticket_create', 'ticket_update', 'push_subscribe', 'push_unsubscribe', 'notification_read', 'can_see_installment', 'installment_save', 'installment_pay', 'installment_bank_update', 'customer_import', 'product_import', 'quote_share_create', 'quote_share_revoke', 'finance_report',
      'survey_save', 'survey_save_design', 'survey_file_add', 'survey_file_delete', 'survey_delete', 'quote_set_survey',
      'solar_settings_save', 'quote_energy_save', 'quote_admin_revise',
      'fb_can_see', 'fb_test_message', 'fb_lead_assign', 'fb_lead_update',
      'partner_name', 'partner_options', 'customer_note_add', 'customer_note_update', 'source_report',
      'is_team_lead', 'can_see_owner', 'can_see_customer', 'can_use_partner', 'source_partner_save', 'source_partner_get',
      'partner_transfer', 'customer_transfer', 'team_save', 'team_set_member');
  if v_la is not null then raise exception 'LỖI KIỂM THỬ: authenticated gọi được hàm ngoài danh sách RPC: %', v_la; end if;
end $$;

select 'TẤT CẢ KIỂM THỬ HÀM NỘI BỘ ĐẠT' as ket_qua;
rollback;
