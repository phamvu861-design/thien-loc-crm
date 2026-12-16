import { forwardRef, useEffect, useImperativeHandle, useRef } from 'react'
import * as THREE from 'three'
import { OrbitControls } from 'three/examples/jsm/controls/OrbitControls.js'
import { cacMat, xepTam, khung } from '../lib/banVe'

const MAU_MAI = { ton: 0x8a97a6, ngoi: 0xb4553c, be_tong: 0xc8c8c4, mat_dat: 0x7fae5e, khac: 0x9aa0a6 }
const rad = (d) => (d * Math.PI) / 180

// Cảnh 3D: nhà / khu đất + tấm pin. Xoay bằng chuột / 2 ngón tay. ref.chupAnh() → PNG (dataURL).
const Canh3D = forwardRef(function Canh3D({ design, roofType }, ref) {
  const box = useRef(null)
  const st = useRef(null)

  useEffect(() => {
    const el = box.current
    const renderer = new THREE.WebGLRenderer({ antialias: true, preserveDrawingBuffer: true })
    renderer.setPixelRatio(Math.min(window.devicePixelRatio, 2))
    renderer.shadowMap.enabled = true
    el.appendChild(renderer.domElement)
    const scene = new THREE.Scene()
    scene.background = new THREE.Color(0xdfeaf5)
    const camera = new THREE.PerspectiveCamera(45, 1, 0.1, 2000)
    camera.position.set(14, 14, 22)
    const controls = new OrbitControls(camera, renderer.domElement)
    controls.enableDamping = true
    controls.maxPolarAngle = Math.PI / 2 - 0.02
    scene.add(new THREE.HemisphereLight(0xffffff, 0x88aa77, 1.1))
    const sun = new THREE.DirectionalLight(0xffffff, 1.6)
    sun.position.set(15, 30, 20); sun.castShadow = true
    sun.shadow.mapSize.set(2048, 2048)
    Object.assign(sun.shadow.camera, { left: -40, right: 40, top: 40, bottom: -40 })
    scene.add(sun)
    const ground = new THREE.Mesh(new THREE.PlaneGeometry(400, 400), new THREE.MeshLambertMaterial({ color: 0xa9c98f }))
    ground.rotation.x = -Math.PI / 2; ground.receiveShadow = true
    scene.add(ground)
    const world = new THREE.Group(); scene.add(world)
    let raf
    const resize = () => {
      const w = el.clientWidth, h = el.clientHeight || 300
      renderer.setSize(w, h); camera.aspect = w / h; camera.updateProjectionMatrix()
    }
    const ro = new ResizeObserver(resize); ro.observe(el); resize()
    const loop = () => { controls.update(); renderer.render(scene, camera); raf = requestAnimationFrame(loop) }
    loop()
    st.current = { renderer, scene, camera, controls, world, first: true }
    return () => { cancelAnimationFrame(raf); ro.disconnect(); controls.dispose(); renderer.dispose(); el.removeChild(renderer.domElement) }
  }, [])

  useEffect(() => {
    const s = st.current
    if (!s) return
    for (const o of [...s.world.children]) { s.world.remove(o); o.traverse((x) => { x.geometry?.dispose(); x.material?.dispose?.() }) }
    const bounds = dungCanh(s.world, design, roofType)
    if (s.first && bounds) { // đặt máy quay nhìn toàn cảnh lần đầu
      const c = bounds.getCenter(new THREE.Vector3()), r = Math.max(8, bounds.getSize(new THREE.Vector3()).length())
      s.controls.target.copy(c); s.camera.position.set(c.x + r * 0.55, r * 0.6, c.z + r * 0.85); s.first = false
    }
  }, [design, roofType])

  useImperativeHandle(ref, () => ({
    chupAnh: () => { const s = st.current; s.renderer.render(s.scene, s.camera); return s.renderer.domElement.toDataURL('image/png') },
    nhinTuNam: () => { const s = st.current; const t = s.controls.target; s.camera.position.set(t.x + 6, 14, t.z + 24) },
  }))

  return <div className="canh-3d" ref={box} />
})
export default Canh3D

function dungCanh(world, design, roofType) {
  const panel = design.panel || { dai: 2.382, rong: 1.134 }
  const mMai = new THREE.MeshLambertMaterial({ color: MAU_MAI[roofType] ?? MAU_MAI.khac, side: THREE.DoubleSide })
  const mTuong = new THREE.MeshLambertMaterial({ color: 0xf3efe6 })
  const mPin = new THREE.MeshPhongMaterial({ color: 0x1b2f5e, specular: 0x6688cc, shininess: 60 })
  const mKhung = new THREE.MeshLambertMaterial({ color: 0xc0c6cc })
  const mVc = new THREE.MeshLambertMaterial({ color: 0x8d6e63 })
  const all = new THREE.Box3()

  for (const b of design.blocks || []) {
    const g = new THREE.Group()
    // Khung toạ độ khối: +z = mặt trước. Xoay để mặt trước quay về hướng az (Bắc = -z thế giới).
    g.rotation.y = rad(180 - Number(b.az))
    g.position.set(Number(b.x) || 0, 0, -(Number(b.y) || 0))
    const w = +b.w, d = +b.d, h = +b.h, t = rad(+b.tilt || 0)

    // Thân nhà
    if (b.shape !== 'dat' && h > 0) {
      const than = new THREE.Mesh(new THREE.BoxGeometry(w, h, d), mTuong)
      than.position.y = h / 2; than.castShadow = than.receiveShadow = true; g.add(than)
    }
    // Đầu hồi (tam giác) cho mái dốc
    if (b.shape === 'mot-mai' || b.shape === 'hai-mai') {
      const sh = new THREE.Shape()
      if (b.shape === 'mot-mai') { sh.moveTo(d / 2, 0); sh.lineTo(-d / 2, 0); sh.lineTo(-d / 2, d * Math.tan(t)) }
      else { sh.moveTo(d / 2, 0); sh.lineTo(-d / 2, 0); sh.lineTo(0, (d / 2) * Math.tan(t)) }
      const hoi = new THREE.Mesh(new THREE.ExtrudeGeometry(sh, { depth: w, bevelEnabled: false }), mTuong)
      hoi.rotation.y = -Math.PI / 2; hoi.position.set(w / 2, h, 0); hoi.castShadow = true; g.add(hoi)
    }

    // Giàn khung cao: sàn mái bằng + cột, kèo, xà gồ thép
    const K = b.shape === 'khung' ? khung(b) : null
    if (K) {
      const san = new THREE.Mesh(new THREE.BoxGeometry(w + 0.1, 0.08, d + 0.1), mMai)
      san.position.y = h + 0.04; san.receiveShadow = true; g.add(san)
      const zTruoc = K.fd / 2 + K.fy, zSau = zTruoc - K.fd, x0 = -K.fw / 2 + K.fx
      const cao = (z) => h + K.fh + (zTruoc - z) * Math.tan(t)
      const kep = (v, a) => Math.min(Math.max(v, -a / 2 + 0.1), a / 2 - 0.1)
      const thanh = (a, b2, day = 0.08) => { // thanh thép từ điểm a tới b2
        const len = a.distanceTo(b2), m = new THREE.Mesh(new THREE.BoxGeometry(day, day, len), mKhung)
        m.position.copy(a).add(b2).multiplyScalar(0.5); m.lookAt(b2); m.castShadow = true; g.add(m)
      }
      const nCot = Math.max(2, Math.ceil(K.fw / 4) + 1)
      for (let i = 0; i < nCot; i++) {
        const x = x0 + (K.fw * i) / (nCot - 1)
        const xc = kep(x, w)
        for (const z of [zTruoc, zSau]) { const zc = kep(z, d); thanh(new THREE.Vector3(xc, h, zc), new THREE.Vector3(xc, cao(zc) - 0.06, zc), 0.1) }
        thanh(new THREE.Vector3(x, cao(zTruoc) - 0.06, zTruoc), new THREE.Vector3(x, cao(zSau) - 0.06, zSau)) // kèo
      }
      const nXa = Math.max(2, Math.ceil(K.fd / 2) + 1)
      for (let j = 0; j < nXa; j++) { const z = zTruoc - (K.fd * j) / (nXa - 1); thanh(new THREE.Vector3(x0, cao(z) - 0.02, z), new THREE.Vector3(x0 + K.fw, cao(z) - 0.02, z), 0.06) }
    }

    for (const mat of cacMat(b)) {
      // Gốc mặt phẳng (mép hiên bên trái nhìn từ ngoài) + 2 trục U (dọc hiên), V (lên dốc), N (pháp tuyến)
      let O, U, V
      if (b.shape === 'mot-mai' || (b.shape === 'hai-mai' && mat.key === 'front')) {
        O = new THREE.Vector3(-w / 2, h, d / 2); U = new THREE.Vector3(1, 0, 0); V = new THREE.Vector3(0, Math.sin(t), -Math.cos(t))
      } else if (b.shape === 'hai-mai') {
        O = new THREE.Vector3(w / 2, h, -d / 2); U = new THREE.Vector3(-1, 0, 0); V = new THREE.Vector3(0, Math.sin(t), Math.cos(t))
      } else if (K) {
        O = new THREE.Vector3(-K.fw / 2 + K.fx, h + K.fh, K.fd / 2 + K.fy); U = new THREE.Vector3(1, 0, 0); V = new THREE.Vector3(0, Math.sin(t), -Math.cos(t))
      } else {
        O = new THREE.Vector3(-w / 2, b.shape === 'dat' ? 0.02 : h, d / 2); U = new THREE.Vector3(1, 0, 0); V = new THREE.Vector3(0, 0, -1)
      }
      const N = new THREE.Vector3().crossVectors(U, V).normalize()
      const at = (u, v, n = 0) => O.clone().addScaledVector(U, u).addScaledVector(V, v).addScaledVector(N, n)
      const basis = (u, v, n) => new THREE.Matrix4().makeBasis(u, v, n)

      // Tấm mái (giàn khung: không có tấm mái, chỉ có khung thép)
      if (!K) {
      const mai = new THREE.Mesh(new THREE.BoxGeometry(mat.u + 0.3, mat.v + 0.15, 0.06), b.shape === 'dat' ? new THREE.MeshLambertMaterial({ color: 0x96b97c }) : mMai)
      mai.setRotationFromMatrix(basis(U, V, N)); mai.position.copy(at(mat.u / 2, mat.v / 2, 0.03))
      mai.receiveShadow = true; g.add(mai)
      }
      // Vật cản
      for (const o of b.faces?.[mat.key]?.obstacles || []) {
        const cao = Number(o.z) || 0.8
        if (K) { // vật cản đứng trên sàn mái, dưới giàn
          const c = Math.cos(t), vc = new THREE.Mesh(new THREE.BoxGeometry(+o.w, cao, +o.h * c), mVc)
          vc.position.set(O.x + +o.x + o.w / 2, h + 0.08 + cao / 2, O.z - (+o.y + o.h / 2) * c); vc.castShadow = true; g.add(vc); continue
        }
        const vc = new THREE.Mesh(new THREE.BoxGeometry(+o.w, +o.h, cao), mVc)
        vc.setRotationFromMatrix(basis(U, V, N)); vc.position.copy(at(+o.x + o.w / 2, +o.y + o.h / 2, cao / 2 + 0.06))
        vc.castShadow = true; g.add(vc)
      }
      // Tấm pin
      for (const p of xepTam(b, mat, panel)) {
        if (!p.on) continue
        const tam = new THREE.Mesh(new THREE.BoxGeometry(p.pu - 0.02, p.pvFull - 0.02, 0.04), mPin)
        tam.castShadow = true
        if (mat.rack) { // giá nghiêng: mép dưới ở v, nghiêng lên phía sau
          const a = rad(mat.tilt), V2 = new THREE.Vector3(0, Math.sin(a), -Math.cos(a)), N2 = new THREE.Vector3().crossVectors(U, V2).normalize()
          const goc = at(p.u + p.pu / 2, p.v, 0.35)
          tam.setRotationFromMatrix(basis(U, V2, N2)); tam.position.copy(goc.addScaledVector(V2, p.pvFull / 2))
          const chan = new THREE.Mesh(new THREE.BoxGeometry(0.05, 0.05, 0.35 + p.pvFull * Math.sin(a)), mKhung)
          chan.setRotationFromMatrix(basis(U, V, N)); chan.position.copy(at(p.u + p.pu / 2, p.v + p.pv, (0.35 + p.pvFull * Math.sin(a)) / 2)); g.add(chan)
        } else {
          tam.setRotationFromMatrix(basis(U, V, N)); tam.position.copy(at(p.u + p.pu / 2, p.v + p.pv / 2, K ? 0.04 : 0.12))
        }
        g.add(tam)
      }
    }
    world.add(g)
    g.updateMatrixWorld(true)
    all.expandByObject(g)
  }
  // Mũi tên chỉ hướng Bắc
  if (!all.isEmpty()) {
    const c = all.getCenter(new THREE.Vector3()), r = all.getSize(new THREE.Vector3()).length() / 2 + 3
    const mui = new THREE.Mesh(new THREE.ConeGeometry(0.6, 1.8, 16), new THREE.MeshBasicMaterial({ color: 0xd1242f }))
    mui.rotation.x = -Math.PI / 2; mui.position.set(c.x, 0.3, c.z - r); world.add(mui)
    const chu = chuB(); chu.position.set(c.x, 0.05, c.z - r - 2); world.add(chu)
  }
  return all.isEmpty() ? null : all
}

function chuB() {
  const cv = document.createElement('canvas'); cv.width = cv.height = 128
  const x = cv.getContext('2d'); x.fillStyle = '#d1242f'; x.font = 'bold 96px sans-serif'; x.textAlign = 'center'; x.textBaseline = 'middle'; x.fillText('B', 64, 70)
  const m = new THREE.Mesh(new THREE.PlaneGeometry(2, 2), new THREE.MeshBasicMaterial({ map: new THREE.CanvasTexture(cv), transparent: true }))
  m.rotation.x = -Math.PI / 2
  return m
}
