import openpyxl,re,json,sys,os,io
from PIL import Image
SRC=sys.argv[1]; OUT=sys.argv[2]   # OUT: thư mục chứa products.json + anh/
os.makedirs(OUT+'/anh',exist_ok=True)
wf=openpyxl.load_workbook(SRC); wv=openpyxl.load_workbook(SRC,data_only=True)
def oneline(s): return re.sub(r'\s+',' ',str(s or '')).strip()
def clean_ml(s):
    lines=[re.sub(r'[ \t]+',' ',l).strip() for l in str(s or '').replace('\r','').split('\n')]
    return '\n'.join(l for l in lines if l)
def imgs(ws):
    m={}
    for im in ws._images: m.setdefault(im.anchor._from.row+1,im)
    return m
def link_of(wsf,r):
    for c in range(1,14):
        h=wsf.cell(r,c).hyperlink
        if h and h.target and h.target.startswith('http'): return h.target
    return None
def warr(t):
    m=re.search(r'BẢO HÀNH\s*0?(\d+)\s*NĂM',t.upper()); return int(m.group(1))*12 if m else None
BRANDS=[('EASYWAY','Easyway'),('DYNESS','Dyness'),('AUXSOL','Auxsol'),('SOLIS','Solis'),('HUAWEI','Huawei'),
        ('SUNGROW','Sungrow'),('EVERCORE','Solis'),(' JA','JA Solar')]
def find_brand(*ts):
    for t in ts:
        u=' '+str(t or '').upper()
        for k,v in BRANDS:
            if k in u: return v
    return None
CODE=re.compile(r'^[A-Z][A-Za-z0-9\-\.\/\(\)\+]*\d[A-Za-z0-9\-\.\/\(\)\+]*$')
def model_of(desc):
    m=re.search(r'Model(?: No)?\s*[:：]?\s*([A-Za-z0-9][^\n,]*?)(?:\s{2,}|\n|$| / |,(?!\d))',desc)
    if m: return m.group(1).strip().rstrip('.')
    first=desc.split('\n')[0].strip()
    tok=re.split(r'\s+\.|\s\.|\s\(|\s/\s',first)[0].strip()
    if CODE.match(tok.split(' ')[0]) and len(tok)<=30 and ' ' not in tok: return tok
    return None
PROMO=re.compile(r'\((GIẢM|GIÁ TỐT|Lưu ý)[^)]*\)?',re.I)
items=[]
def add(**k): items.append(k)
DEV={'AUXSOL HYBRID','AUXSOL BÁM TẢI','Pin lưu trữ','Huawei','Tủ lưu trữ BESS ','Solis hybrid','Solis ongrid','Sungrow'}
for sh in wv.sheetnames:
    if sh not in DEV: continue
    ws=wv[sh]; wsf=wf[sh]; ims=imgs(wsf); sec=''; w=None
    for r in range(3,ws.max_row+1):
        row=[ws.cell(r,c).value for c in range(1,13)]
        pr=[x for x in row[5:9] if isinstance(x,(int,float))]
        if not(row[1] and row[2] and pr):
            t=' '.join(str(x) for x in row if x)
            if t.strip() and not pr:
                sec=oneline(t); w=warr(t) or w
            continue
        if sh=='Pin lưu trữ' and 'TỦ' in sec.upper(): continue   # trùng sheet Tủ BESS
        rawname=oneline(row[1]); promo=PROMO.search(rawname)
        name=oneline(PROMO.sub('',rawname)).strip(' -')
        desc=clean_ml(row[2]); model=model_of(desc)
        brand=find_brand(sh if sh not in ('Pin lưu trữ','Tủ lưu trữ BESS ') else '', rawname, sec, desc)
        S=sec.upper(); N=name.upper()
        if 'GATEWAY' in N: kind=None
        elif 'HYBRID' in S and not re.search(r'METER|TỦ|PIN|BÌNH',N): kind='Biến tần hybrid'
        elif ('BÁM TẢI' in S or 'C&I' in S) and 'PHỤ KIỆN' not in S: kind='Biến tần bám tải'
        else: kind=None
        nm=re.sub(r'(?i)\b(auxsol|solis|huawei|sungrow)\b','',name).strip()
        nm=re.sub(r'(?i)^bám tải\s*','',nm) if kind=='Biến tần bám tải' else nm
        nm=re.sub(r'(?i)\s*hybrid\s*',' ',nm).strip() if kind=='Biến tần hybrid' else nm
        if kind:
            extra=''
            if 'ÁP CAO' in S and 'ÁP CAO' not in N: extra=' áp cao'
            if ('ÁP THẤP' in S or 'ÁP THÁP' in S) and 'ÁP TH' not in N: extra=' áp thấp'
            full=f'{kind} {brand} {nm}{extra}'
        else:
            full=name if (brand and brand.split()[0].upper() in N) or not brand else f'{brand} {name}'
        if 'DYNESS TOWER' in S and not N.startswith('DYNESS'): full=f'Dyness Tower – {name}'
        if 'STACK 100' in S and N.startswith(('PACK','BỘ')): full=f'Dyness Stack100 – {name}'
        if 'EASYWAY 16KWH (HV)' in S and not N.startswith('PACK'): full=f'Easyway 16kWh HV – {name}'
        if '7600HP' in S and 'EASYWAY' not in N: full=f'Easyway 7600HP – {name}'
        if '9200H' in S and 'UNIV9200H' not in N: full=f'Easyway UNIV9200H – {name}'
        full=oneline(full)
        status=oneline(row[9]); note=oneline(row[10])
        nl=[]
        if promo: nl.append(promo.group(0).strip('()'))
        if note and not re.fullmatch(r'[\d.]+',note): nl.append(note)
        add(sheet=sh,row=r,name=full,brand=brand,model=model,desc=desc,price=round(row[5]),cost=round(row[8]),
            status=status,warranty=w or 0,ds=link_of(wsf,r),img=ims.get(r),unit='cái',note='; '.join(nl),section=sec)
# Tấm pin: dòng 4-16, giá theo đ/W -> 1 tấm. Bán = Niêm yết (I), vốn = Pallet (G)
sh='tấm pin+dây cáp'; ws=wv[sh]; wsf=wf[sh]; ims=imgs(wsf)
lastw=''; lastb=None
for r in range(4,17):
    row=[ws.cell(r,c).value for c in range(1,13)]
    if not row[0] or not isinstance(row[8],(int,float)): continue
    txt=' '.join(str(x or '') for x in row[:3])
    wp=re.search(r'(\d{3})\s*W',txt); wp=int(wp.group(1))
    gv=row[6] if isinstance(row[6],(int,float)) else row[5]
    mm=re.search(r'model[:\s,]*\s*([A-Z0-9][A-Za-z0-9\-\/\.]+)',str(row[1] or '')+' '+str(row[2] or ''),re.I)
    raw=oneline(row[0]); brand=find_brand(raw) or ('AE Solar' if 'AE' in raw else 'GCL' if 'GCL' in raw else 'Leapton' if 'LEAPTON' in raw.upper() else 'AIKO' if 'AIKO' in raw.upper() else None)
    desc=clean_ml('\n'.join(str(x) for x in (row[1],row[4]) if x))
    st=oneline(row[9]); wtxt=oneline(row[10]) or (lastw if brand==lastb else ''); lastw=wtxt; lastb=brand
    add(sheet=sh,row=r,name=f'Tấm pin {brand} {wp}Wp' + (' ' + re.sub(r'(?i).*?(hai mặt kính.*)$',r'\1',raw) if 'mặt kính' in raw else ''),
        brand=brand,model=mm.group(1).rstrip(',') if mm else None,desc=desc+(f'\nBảo hành: {wtxt}' if wtxt else '')+f'\nGiá niêm yết {row[8]:,.0f} đ/Wp × {wp} Wp.',
        price=round(row[8]*wp),cost=round(gv*wp),status=st,warranty=144 if '12 năm' in wtxt else 180 if '15 năm' in wtxt else 0,
        ds=link_of(wsf,r),img=ims.get(r),unit='tấm',note='',section='TẤM PIN')
# Dây cáp, MC4: bán = giá dưới 1000m (D), vốn = lô vừa (E)
for r,brand,sec in [(41,'Leader','CÁP DC LEADER'),(42,'Leader','CÁP DC LEADER'),(43,'Leader','CÁP DC LEADER'),(44,'Leader','MC4'),(45,'Leader','MC4'),(46,'Staubli','MC4'),
                    (49,'Sunkean','CÁP DC SUNKEAN'),(50,'Sunkean','CÁP DC SUNKEAN'),(55,'Leader','CÁP BATTERY LEADER'),(56,'Leader','CÁP BATTERY LEADER'),(59,'Sunkean','CÁP BATTERY SUNKEAN')]:
    row=[ws.cell(r,c).value for c in range(1,13)]
    b=oneline(row[1]); d=row[3] if isinstance(row[3],(int,float)) else None; e=row[4] if isinstance(row[4],(int,float)) else None
    f_=row[5] if isinstance(row[5],(int,float)) else None
    price=d or e or f_; cost=e or f_ or d
    if 'MC4' in b: name=f'Đầu nối {b}'; unit='bộ'
    elif 'BATTERY' in sec: name=f'Cáp battery {brand} {b}'; unit='mét'
    else: name=f'Cáp DC {brand} {b.replace("Cáp ","")} mm²'; unit='mét'
    if 'Staubli' in b: name='Đầu nối MC4 Staubli (theo máy)'
    add(sheet=sh,row=r,name=name,brand=brand,model=None,desc=f'{sec}. Giá theo {unit}, đã gồm VAT.'+(' Không cắt lẻ.' if row[3]=='Không cắt lẻ' else ''),
        price=round(price),cost=round(cost),status='Liên hệ',warranty=120 if 'SUNKEAN' in sec else 0,ds=link_of(wsf,r),img=None,unit=unit,note='',section=sec)
# ---- mã hàng + bỏ trùng ----
def slug(s): return re.sub(r'[^A-Z0-9]+','-',s.upper()).strip('-')[:40]
SH={'AUXSOL HYBRID':'AXH','AUXSOL BÁM TẢI':'AXB','Pin lưu trữ':'PIN','Huawei':'HW','Tủ lưu trữ BESS ':'BESS','Solis hybrid':'SLH','Solis ongrid':'SLO','Sungrow':'SG','tấm pin+dây cáp':'TP'}
out=[]; seen={}; skus=set(); dup=[]
for it in items:
    key=((it['model'] or '').upper().replace(' ','')+'|'+it['name'].upper()) if it['model'] else ''
    if key and key in seen:
        dup.append((it['sheet'],it['row'],it['name'])); continue
    sku=slug(it['model']) if it['model'] else f"HV-{SH[it['sheet']]}-{it['row']:02d}"
    base=sku; i=2
    while sku in skus: sku=f'{base}-{i}'; i+=1
    skus.add(sku); it['sku']=sku
    if key: seen[key]=it
    st=it['status'].upper()
    it['active']=not ('DỪNG' in st or 'NGỪNG' in st)
    if it['img'] is not None:
        im=Image.open(io.BytesIO(it['img']._data())); im=im.convert('RGBA')
        bg=Image.new('RGB',im.size,(255,255,255)); bg.paste(im,mask=im.split()[3]); im=bg
        im.thumbnail((640,640)); fn=sku.lower()+'.jpg'; im.save(f'{OUT}/anh/{fn}','JPEG',quality=82,optimize=True)
        it['image']='/sp/'+fn
    else: it['image']=None
    del it['img']; out.append(it)
json.dump(out,open(OUT+'/products.json','w'),ensure_ascii=False,indent=1)
print('sản phẩm',len(out),'bỏ trùng',len(dup),dup)
print('ảnh',sum(1 for x in out if x['image']),'datasheet',sum(1 for x in out if x['ds']),'ngừng bán',[x['name'] for x in out if not x['active']])
