// Hợp đồng mẫu: đợt thanh toán mặc định (giống hàm contract_default_terms trong database) và các phép tính in.
export const MAU_HD = { company: 'Mẫu khách công ty (Cung cấp và lắp đặt)', individual: 'Mẫu khách cá nhân (Thi công lắp đặt)' }

export function dotMacDinh(template) {
  return template === 'company'
    ? [
        { label: 'Tạm ứng', percent: 50, condition: 'trong vòng 03 ngày làm việc kể từ ngày ký hợp đồng, để đảm bảo thực hiện hợp đồng và làm cơ sở để sản xuất' },
        { label: 'Thanh toán đợt 2', percent: 40, condition: 'trong vòng 03 ngày làm việc sau khi Bên B tập kết đầy đủ vật tư và thi công lắp đặt' },
        { label: 'Thanh toán đợt 3', percent: 10, condition: 'trong vòng 03 ngày làm việc sau khi hoàn tất đóng điện và nghiệm thu' },
      ]
    : [
        { label: 'Đợt 1', percent: 30, condition: 'Sau khi ký hợp đồng, Bên A tạm ứng cho Bên B' },
        { label: 'Đợt 2', percent: 40, condition: 'Sau khi Bên B tập kết vật tư đến công trình' },
        { label: 'Đợt 3', percent: 20, condition: 'Sau khi hoàn thiện công tác lắp đặt' },
        { label: 'Đợt 4', percent: 10, condition: 'Sau khi công trình nghiệm thu đưa vào hoạt động' },
      ]
}

export const tongPhanTram = (terms) => (terms || []).reduce((s, t) => s + (Number(t.percent) || 0), 0)

// Số tiền từng đợt: làm tròn đến đồng, đợt cuối nhận phần còn lại để tổng đúng bằng giá trị hợp đồng
export function chiaDot(value, terms) {
  const v = Math.round(Number(value) || 0)
  let daChia = 0
  return (terms || []).map((t, i, arr) => {
    const tien = i === arr.length - 1 ? v - daChia : Math.round((v * Number(t.percent)) / 100)
    daChia += tien
    return { ...t, tien }
  })
}

// Đoán số pha và loại hệ từ các dòng báo giá (tên biến tần thường có "1 pha" / "3 pha", pin lưu trữ)
export function thongTinHe(items) {
  const text = (items || []).map((i) => i.description || '').join(' \n ')
  const pha = /3\s*pha|3\s*phase|\b3P\b/i.test(text) ? '3 Pha' : /1\s*pha|1\s*phase|\b1P\b/i.test(text) ? '1 Pha' : ''
  const luuTru = /lưu trữ|pin lithium|battery|\d\s*kwh/i.test(text)
  return { pha, loai: luuTru ? 'hybrid có lưu trữ' : 'nối lưới' }
}

// "ngày 05 tháng 02 năm 2027"
export function ngayChu(d) {
  if (!d) return 'ngày … tháng … năm ……'
  const [y, m, dd] = String(d).slice(0, 10).split('-')
  return `ngày ${dd} tháng ${m} năm ${y}`
}
