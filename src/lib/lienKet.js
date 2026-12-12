import { select } from './api'

// Mối nối Đơn hàng ↔ Hợp đồng ↔ Báo giá (hợp đồng lưu cả quote_id và order_id, từ v0.4).
// Trả về Map: order_id → { code (mã HĐ), quote_id, quote_code, quote_title, customer_id }
export async function loadOrderLinks() {
  const rows = await select('contracts', 'order_id, code, quote_id, customer_id, quotes(code, title)', (x) => x.not('order_id', 'is', null))
  return new Map(rows.map((k) => [k.order_id, {
    code: k.code, quote_id: k.quote_id, quote_code: k.quotes?.code, quote_title: k.quotes?.title, customer_id: k.customer_id,
  }]))
}

// Vai trò được xem tiền đã thu / còn nợ (giống trang Công nợ)
export const MONEY_ROLES = ['admin', 'manager', 'accountant', 'sales']
