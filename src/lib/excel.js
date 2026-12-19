// v1.21: đọc / ghi file Excel (.xlsx) không cần thư viện ngoài.
// .xlsx là file zip chứa XML: đọc bằng DecompressionStream('deflate-raw') của trình duyệt,
// ghi bằng zip "stored" (không nén) + CRC32. Đọc thêm được .csv (dấu phẩy, chấm phẩy hoặc tab).

const enc = new TextEncoder()
const dec = new TextDecoder()

// ---------- ZIP ----------
async function inflate(bytes) {
  const ds = new DecompressionStream('deflate-raw')
  const stream = new Blob([bytes]).stream().pipeThrough(ds)
  return new Uint8Array(await new Response(stream).arrayBuffer())
}

async function docZip(buf) {
  const u8 = new Uint8Array(buf)
  const dv = new DataView(buf)
  let eocd = -1
  for (let i = u8.length - 22; i >= Math.max(0, u8.length - 65557); i--) {
    if (dv.getUint32(i, true) === 0x06054b50) { eocd = i; break }
  }
  if (eocd < 0) throw new Error('File không phải Excel (.xlsx) hợp lệ.')
  const n = dv.getUint16(eocd + 10, true)
  let p = dv.getUint32(eocd + 16, true)
  const files = {}
  for (let k = 0; k < n; k++) {
    if (dv.getUint32(p, true) !== 0x02014b50) break
    const method = dv.getUint16(p + 10, true)
    const csize = dv.getUint32(p + 20, true)
    const nlen = dv.getUint16(p + 28, true); const xlen = dv.getUint16(p + 30, true); const clen = dv.getUint16(p + 32, true)
    const off = dv.getUint32(p + 42, true)
    const name = dec.decode(u8.subarray(p + 46, p + 46 + nlen))
    files[name] = { method, csize, off }
    p += 46 + nlen + xlen + clen
  }
  return {
    has: (name) => !!files[name],
    async text(name) {
      const f = files[name]
      if (!f) return null
      const l = f.off
      const start = l + 30 + dv.getUint16(l + 26, true) + dv.getUint16(l + 28, true)
      const raw = u8.subarray(start, start + f.csize)
      if (f.method === 0) return dec.decode(raw)
      if (f.method === 8) return dec.decode(await inflate(raw))
      throw new Error('File Excel dùng kiểu nén không hỗ trợ. Mở bằng Excel rồi "Lưu thành" .xlsx lại.')
    },
  }
}

const CRC = (() => {
  const t = new Uint32Array(256)
  for (let n = 0; n < 256; n++) {
    let c = n
    for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1
    t[n] = c >>> 0
  }
  return t
})()
function crc32(u8) {
  let c = 0xffffffff
  for (let i = 0; i < u8.length; i++) c = CRC[(c ^ u8[i]) & 0xff] ^ (c >>> 8)
  return (c ^ 0xffffffff) >>> 0
}

function taoZip(entries) {
  const parts = []; const central = []; let off = 0
  for (const [name, text] of entries) {
    const nm = enc.encode(name); const data = enc.encode(text); const crc = crc32(data)
    const h = new DataView(new ArrayBuffer(30))
    h.setUint32(0, 0x04034b50, true); h.setUint16(4, 20, true); h.setUint16(6, 0x0800, true) // UTF-8 tên file
    h.setUint32(14, crc, true); h.setUint32(18, data.length, true); h.setUint32(22, data.length, true); h.setUint16(26, nm.length, true)
    parts.push(new Uint8Array(h.buffer), nm, data)
    const c = new DataView(new ArrayBuffer(46))
    c.setUint32(0, 0x02014b50, true); c.setUint16(4, 20, true); c.setUint16(6, 20, true); c.setUint16(8, 0x0800, true)
    c.setUint32(16, crc, true); c.setUint32(20, data.length, true); c.setUint32(24, data.length, true); c.setUint16(28, nm.length, true)
    c.setUint32(42, off, true)
    central.push(new Uint8Array(c.buffer), nm)
    off += 30 + nm.length + data.length
  }
  const csize = central.reduce((s, x) => s + x.length, 0)
  const e = new DataView(new ArrayBuffer(22))
  e.setUint32(0, 0x06054b50, true); e.setUint16(8, entries.length, true); e.setUint16(10, entries.length, true)
  e.setUint32(12, csize, true); e.setUint32(16, off, true)
  return new Blob([...parts, ...central, new Uint8Array(e.buffer)], { type: 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet' })
}

// ---------- XML nhỏ ----------
const unXml = (s) => s.replace(/&(#x[0-9a-f]+|#\d+|amp|lt|gt|quot|apos);/gi, (_, e) => {
  if (e[0] === '#') return String.fromCodePoint(e[1] === 'x' || e[1] === 'X' ? parseInt(e.slice(2), 16) : parseInt(e.slice(1), 10))
  return { amp: '&', lt: '<', gt: '>', quot: '"', apos: "'" }[e.toLowerCase()]
})
const xml = (s) => String(s).replace(/[\u0000-\u0008\u000b\u000c\u000e-\u001f]/g, '')
  .replace(/&/g, '&amp;').replace(/</g, '&lt;').replace(/>/g, '&gt;').replace(/"/g, '&quot;')
const attr = (tag, name) => {
  const m = tag.match(new RegExp('\\s' + name + '="([^"]*)"'))
  return m ? unXml(m[1]) : null
}
// nối các <t>…</t> (bỏ phần phiên âm <rPh>)
const chuTrong = (s) => [...s.replace(/<rPh\b[\s\S]*?<\/rPh>/g, '').matchAll(/<t(?:\s[^>]*)?>([\s\S]*?)<\/t>|<t(?:\s[^>]*)?\/>/g)]
  .map((m) => unXml(m[1] || '')).join('')
const cotSo = (ref) => {
  let n = 0
  for (const ch of ref.replace(/\d+/g, '')) n = n * 26 + (ch.charCodeAt(0) - 64)
  return n - 1
}
const tenCot = (i) => { let s = ''; i++; while (i > 0) { const m = (i - 1) % 26; s = String.fromCharCode(65 + m) + s; i = Math.floor((i - 1) / 26) } return s }
// 15000000.000000002 → "15000000"
const soGon = (v) => { const x = Number(v); return Number.isFinite(x) ? String(Math.round(x * 1e9) / 1e9) : v }

// ---------- ĐỌC ----------
// Trả về mảng dòng (mảng chuỗi) của trang tính đầu tiên.
export async function docBang(file) {
  const ten = (file.name || '').toLowerCase()
  const buf = await file.arrayBuffer()
  const u8 = new Uint8Array(buf)
  if (ten.endsWith('.xls') && !(u8[0] === 0x50 && u8[1] === 0x4b)) {
    throw new Error('File .xls (Excel 97-2003) chưa đọc được. Mở bằng Excel → Lưu thành → Excel Workbook (.xlsx).')
  }
  if (u8[0] === 0x50 && u8[1] === 0x4b) return docXlsx(buf)
  return docCsv(dec.decode(buf))
}

async function docXlsx(buf) {
  const z = await docZip(buf)
  const ss = []
  const sst = await z.text('xl/sharedStrings.xml')
  if (sst) for (const m of sst.matchAll(/<si>([\s\S]*?)<\/si>|<si\/>/g)) ss.push(chuTrong(m[1] || ''))
  // trang tính đầu tiên theo workbook.xml
  let path = 'xl/worksheets/sheet1.xml'
  const wb = await z.text('xl/workbook.xml'); const rels = await z.text('xl/_rels/workbook.xml.rels')
  const sheet = wb && wb.match(/<sheet\b[^>]*>/)
  if (sheet && rels) {
    const rid = attr(sheet[0], 'r:id')
    const rel = [...rels.matchAll(/<Relationship\b[^>]*>/g)].map((m) => m[0]).find((t) => attr(t, 'Id') === rid)
    if (rel) {
      const t = attr(rel, 'Target')
      path = t.startsWith('/') ? t.slice(1) : 'xl/' + t.replace(/^\.\//, '')
    }
  }
  const s = await z.text(path)
  if (!s) throw new Error('Không đọc được trang tính đầu tiên trong file.')
  const rows = []
  for (const rm of s.matchAll(/<row\b([^>]*)>([\s\S]*?)<\/row>|<row\b([^>]*)\/>/g)) {
    const rAttr = rm[1] ?? rm[3]
    const rn = Number(attr('<x ' + rAttr, 'r')) || rows.length + 1
    const row = []
    let ci = 0
    for (const cm of (rm[2] || '').matchAll(/<c\b([^>]*?)(?:\/>|>([\s\S]*?)<\/c>)/g)) {
      const a = '<x ' + cm[1]
      const ref = attr(a, 'r'); if (ref) ci = cotSo(ref)
      const t = attr(a, 't'); const body = cm[2] || ''
      const vm = body.match(/<v>([\s\S]*?)<\/v>/)
      let v = ''
      if (t === 's') v = vm ? ss[Number(vm[1])] ?? '' : ''
      else if (t === 'inlineStr') v = chuTrong(body)
      else if (t === 'b') v = vm && vm[1] === '1' ? 'TRUE' : 'FALSE'
      else if (t === 'str' || t === 'e') v = vm ? unXml(vm[1]) : ''
      else v = vm ? soGon(unXml(vm[1])) : ''
      row[ci] = v
      ci++
    }
    rows[rn - 1] = Array.from(row, (x) => x ?? '')
  }
  return Array.from(rows, (x) => x || [])
}

function docCsv(text) {
  text = text.replace(/^\uFEFF/, '')
  const dong1 = text.split(/\r?\n/, 1)[0]
  const sep = [';', '\t', ','].map((c) => [c, dong1.split(c).length]).sort((a, b) => b[1] - a[1])[0][0]
  const rows = []; let row = []; let cur = ''; let q = false
  for (let i = 0; i < text.length; i++) {
    const ch = text[i]
    if (q) {
      if (ch === '"') { if (text[i + 1] === '"') { cur += '"'; i++ } else q = false } else cur += ch
    } else if (ch === '"') q = true
    else if (ch === sep) { row.push(cur); cur = '' }
    else if (ch === '\n' || ch === '\r') {
      if (ch === '\r' && text[i + 1] === '\n') i++
      row.push(cur); rows.push(row); row = []; cur = ''
    } else cur += ch
  }
  if (cur || row.length) { row.push(cur); rows.push(row) }
  return rows
}

// ---------- GHI ----------
// sheets: [{ ten, cols: [{label, get(row), so?: true (số, định dạng 1.000), rong?}], rows }]
export function taoExcel(sheets) {
  const sheetXml = (sh) => {
    const cols = sh.cols
    const widths = cols.map((c, i) => c.rong || Math.min(50, Math.max(10, String(c.label).length + 2,
      ...sh.rows.slice(0, 200).map((r) => String(c.get(r) ?? '').length + 1))))
    const cell = (v, ref, so, s) => {
      if (v == null || v === '') return ''
      if (so && v !== '' && Number.isFinite(Number(v))) return `<c r="${ref}" s="${s || 2}"><v>${Number(v)}</v></c>`
      return `<c r="${ref}" t="inlineStr"${s ? ` s="${s}"` : ''}><is><t xml:space="preserve">${xml(v)}</t></is></c>`
    }
    const hdr = `<row r="1">${cols.map((c, i) => cell(c.label, tenCot(i) + 1, false, 1)).join('')}</row>`
    const body = sh.rows.map((r, ri) => `<row r="${ri + 2}">${cols.map((c, i) => cell(c.get(r), tenCot(i) + (ri + 2), c.so)).join('')}</row>`).join('')
    return '<?xml version="1.0" encoding="UTF-8" standalone="yes"?>'
      + '<worksheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      + '<sheetViews><sheetView workbookViewId="0"><pane ySplit="1" topLeftCell="A2" activePane="bottomLeft" state="frozen"/></sheetView></sheetViews>'
      + `<cols>${widths.map((w, i) => `<col min="${i + 1}" max="${i + 1}" width="${w}" customWidth="1"/>`).join('')}</cols>`
      + `<sheetData>${hdr}${body}</sheetData></worksheet>`
  }
  const tenTrang = (s, i) => xml(String(s || 'Trang ' + (i + 1)).replace(/[\\/?*[\]:]/g, ' ').slice(0, 31))
  const files = [
    ['[Content_Types].xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Types xmlns="http://schemas.openxmlformats.org/package/2006/content-types">'
      + '<Default Extension="rels" ContentType="application/vnd.openxmlformats-package.relationships+xml"/><Default Extension="xml" ContentType="application/xml"/>'
      + '<Override PartName="/xl/workbook.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.sheet.main+xml"/>'
      + '<Override PartName="/xl/styles.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.styles+xml"/>'
      + sheets.map((_, i) => `<Override PartName="/xl/worksheets/sheet${i + 1}.xml" ContentType="application/vnd.openxmlformats-officedocument.spreadsheetml.worksheet+xml"/>`).join('')
      + '</Types>'],
    ['_rels/.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      + '<Relationship Id="rId1" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/officeDocument" Target="xl/workbook.xml"/></Relationships>'],
    ['xl/workbook.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><workbook xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main" xmlns:r="http://schemas.openxmlformats.org/officeDocument/2006/relationships"><sheets>'
      + sheets.map((sh, i) => `<sheet name="${tenTrang(sh.ten, i)}" sheetId="${i + 1}" r:id="rId${i + 1}"/>`).join('') + '</sheets></workbook>'],
    ['xl/_rels/workbook.xml.rels', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><Relationships xmlns="http://schemas.openxmlformats.org/package/2006/relationships">'
      + sheets.map((_, i) => `<Relationship Id="rId${i + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/worksheet" Target="worksheets/sheet${i + 1}.xml"/>`).join('')
      + `<Relationship Id="rId${sheets.length + 1}" Type="http://schemas.openxmlformats.org/officeDocument/2006/relationships/styles" Target="styles.xml"/></Relationships>`],
    ['xl/styles.xml', '<?xml version="1.0" encoding="UTF-8" standalone="yes"?><styleSheet xmlns="http://schemas.openxmlformats.org/spreadsheetml/2006/main">'
      + '<fonts count="2"><font><sz val="11"/><name val="Calibri"/></font><font><b/><sz val="11"/><name val="Calibri"/></font></fonts>'
      + '<fills count="3"><fill><patternFill patternType="none"/></fill><fill><patternFill patternType="gray125"/></fill>'
      + '<fill><patternFill patternType="solid"><fgColor rgb="FFDDEBFF"/><bgColor indexed="64"/></patternFill></fill></fills>'
      + '<borders count="1"><border><left/><right/><top/><bottom/><diagonal/></border></borders>'
      + '<cellStyleXfs count="1"><xf numFmtId="0" fontId="0" fillId="0" borderId="0"/></cellStyleXfs>'
      + '<cellXfs count="3"><xf numFmtId="0" fontId="0" fillId="0" borderId="0" xfId="0"/>'
      + '<xf numFmtId="0" fontId="1" fillId="2" borderId="0" xfId="0" applyFont="1" applyFill="1"/>'
      + '<xf numFmtId="3" fontId="0" fillId="0" borderId="0" xfId="0" applyNumberFormat="1"/></cellXfs>'
      + '<cellStyles count="1"><cellStyle name="Normal" xfId="0" builtinId="0"/></cellStyles></styleSheet>'],
    ...sheets.map((sh, i) => [`xl/worksheets/sheet${i + 1}.xml`, sheetXml(sh)]),
  ]
  return taoZip(files)
}

export function taiFile(blob, ten) {
  const a = document.createElement('a')
  a.href = URL.createObjectURL(blob); a.download = ten
  document.body.appendChild(a); a.click(); a.remove()
  setTimeout(() => URL.revokeObjectURL(a.href), 1000)
}

// Xuất 1 bảng ra .xlsx. cols: [{label, get(row), so?}]
export function xuatExcel(ten, cols, rows) {
  taiFile(taoExcel([{ ten: 'Dữ liệu', cols, rows }]), ten.replace(/[\\/:*?"<>|]/g, '-') + '.xlsx')
}
