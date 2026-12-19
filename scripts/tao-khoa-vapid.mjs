// v1.19: tạo khoá VAPID (thông báo đẩy) và in ra 1 dòng JSON để chuyển THẲNG vào wrangler secret, không hiện lên màn hình:
//   node scripts/tao-khoa-vapid.mjs | npx wrangler secret put VAPID_JWK --env thu     (bản thử)
//   node scripts/tao-khoa-vapid.mjs | npx wrangler secret put VAPID_JWK               (bản thật)
// Đổi khoá thì mọi máy đã bật thông báo phải bật lại.
const k = await crypto.subtle.generateKey({ name: 'ECDSA', namedCurve: 'P-256' }, true, ['sign'])
const { kty, crv, x, y, d } = await crypto.subtle.exportKey('jwk', k.privateKey)
process.stdout.write(JSON.stringify({ kty, crv, x, y, d }))
