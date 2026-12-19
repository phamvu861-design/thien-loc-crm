-- CHỈ ĐỌC, không sửa gì. Kiểm tra trình duyệt (anon = chưa đăng nhập, authenticated = đã đăng nhập)
-- có gọi được hàm nội bộ nào không. Chạy được trên cả project THỬ và THẬT.
-- Kết quả đúng: 1 dòng "OK" (25 RPC trước v1.5.0, 31 từ v1.5.0, 44 từ v1.6.0, 51 từ v1.7.0, 52 từ v1.8.0, 53 từ v1.9.0, 57 từ v1.11.0, 62 từ v1.12.0, 72 từ v1.13.0, 73 từ v1.15.1, 74 từ v1.16.0, 77 từ v1.17.0, 83 từ v1.18.0, 86 từ v1.19.0, 90 từ v1.20.0, 92 từ v1.21.0, 94 từ v1.22.0; giao diện được mở cho authenticated, anon không gọi được hàm nào).
with ham as (
  select p.oid::regprocedure::text as ten, p.proname,
         has_function_privilege('anon', p.oid, 'execute') as anon_goi_duoc,
         has_function_privilege('authenticated', p.oid, 'execute') as dang_nhap_goi_duoc
  from pg_proc p where p.pronamespace = 'public'::regnamespace
), rpc as (
  select unnest(array['add_payment','admin_save_user','app_role','branch_save','can_see_branch','cancel_order',
    'contract_create','contract_delete_draft','contract_review','contract_sign','contract_submit','contract_update',
    'create_order','customer_save','customer_set_stage','dashboard_summary','is_active_user','maintenance_assign',
    'maintenance_done','product_save','quote_review','quote_save','quote_set_status','quote_submit','stock_move',
    -- v1.5.0
    'delivery_create','delivery_set_serials','delivery_delete','acceptance_save','payment_request_create','vat_invoice_save',
    -- v1.6.0
    'fund_save','fund_transfer','finance_settings_save','partner_save','purchase_create','purchase_void',
    'commission_save','commission_delete','install_save','expense_create','expense_void','contract_profit','admin_user_emails','my_profile_save','task_save','task_set_status','is_my_member','can_work_install','can_see_install','install_schedule','install_step_done','ticket_create','ticket_update','push_subscribe','push_unsubscribe','notification_read','can_see_installment','installment_save','installment_pay','installment_bank_update','customer_import','product_import','quote_share_create','quote_share_revoke','finance_report',
    -- v1.7.0
    'survey_save','survey_save_design','survey_file_add','survey_file_delete','survey_delete','quote_set_survey','solar_settings_save',
    -- v1.8.0
    'quote_energy_save',
    -- v1.9.0
    'quote_admin_revise',
    -- v1.11.0
    'fb_can_see','fb_test_message','fb_lead_assign','fb_lead_update',
    -- v1.12.0
    'partner_name','partner_options','customer_note_add','customer_note_update','source_report',
    -- v1.13.0
    'is_team_lead','can_see_owner','can_see_customer','can_use_partner','source_partner_save','source_partner_get',
    'partner_transfer','customer_transfer','team_save','team_set_member']) as proname
), loi as (
  select 'LỖ HỔNG' as ket_qua, ten as ham,
         case when anon_goi_duoc then 'chưa đăng nhập cũng gọi được' else 'người đã đăng nhập gọi được hàm nội bộ' end as chi_tiet
  from ham
  where anon_goi_duoc or (dang_nhap_goi_duoc and proname not in (select proname from rpc))
)
select * from loi
union all
select 'OK', (select count(*) from ham where dang_nhap_goi_duoc)::text || ' hàm mở cho người đã đăng nhập',
       'không có hàm nội bộ nào bị mở'
where not exists (select 1 from loi);
