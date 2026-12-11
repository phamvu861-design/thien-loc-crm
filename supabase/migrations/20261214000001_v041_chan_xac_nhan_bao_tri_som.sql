-- =====================================================================
-- v0.4.1 · Không cho xác nhận "Đã bảo trì" khi còn hơn 7 ngày mới tới hạn
-- (tránh bấm nhầm các lần bảo trì của nhiều năm sau). Thay maintenance_done của v0.4.0.
-- =====================================================================
create or replace function public.maintenance_done(p_id uuid, p_note text default null, p_done_on date default null)
returns void language plpgsql security definer set search_path = '' as $$
declare m record; v_role text;
begin
  v_role := public.require_role('admin','manager','sales','technician','installer');
  select mt.*, k.branch_id, k.customer_id into m
  from public.maintenance mt join public.contracts k on k.id = mt.contract_id where mt.id = p_id for update of mt;
  if not found or not public.can_see_branch(m.branch_id) then
    raise exception 'Không tìm thấy lịch bảo trì.' using errcode = '42501';
  end if;
  if v_role not in ('admin','manager') and m.assignee_id is distinct from auth.uid() then
    raise exception 'Chỉ người được giao hoặc quản lý mới xác nhận được lịch bảo trì này.' using errcode = '42501';
  end if;
  if m.status = 'done' then raise exception 'Lịch này đã xác nhận bảo trì rồi.' using errcode = '22023'; end if;
  if m.due_date > current_date + 7 then
    raise exception 'Chưa tới hạn bảo trì (hạn %). Chỉ xác nhận được khi còn 7 ngày trở xuống hoặc đã quá hạn.',
      to_char(m.due_date, 'DD/MM/YYYY') using errcode = '22023';
  end if;
  update public.maintenance set status = 'done', done_on = coalesce(p_done_on, current_date),
    done_by = auth.uid(), result_note = nullif(trim(p_note),'')
  where id = p_id;
  if (select stage from public.customers where id = m.customer_id) = 'accepted' then
    perform public.set_customer_stage_internal(m.customer_id, 'maintaining', 'Tự động: đã bảo trì lần ' || m.seq);
  end if;
  perform public.log_audit('done', 'maintenance', p_id::text, jsonb_build_object('note', p_note));
end $$;
