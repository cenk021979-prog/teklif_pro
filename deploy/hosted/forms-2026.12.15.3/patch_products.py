"""Integrate quote-print-data-v9.js with the deployed Flutter print screen."""

def patch_products(source: str) -> str:
    def once(old, new):
        nonlocal source
        if source.count(old) != 1:
            raise ValueError(f'Expected one quote viewer marker: {old[:60]}')
        source = source.replace(old, new, 1)

    once('    screen.teklifPrintToken=token',
         '''    screen.teklifPrintToken=token
    screen.productSelection=null
    screen.productRows=null''')
    once('    return v.G.window.teklifRenderQuotePdf({...data,style,showVat,kind})',
         '''    if(screen.productRows==null&&data.productImages&&screen.c!=null){
      const rows=Object.keys(data.productImages)
      if(rows.length)screen.p({$0(){
        screen.productRows=rows
        screen.productSelection=new Set(rows)
        screen.chooseProductImages=async()=>{
          if(screen.c==null||screen.r||token!==A.a7T())return
          const selected=await v.G.window.teklifChooseProductImages(data,screen.productSelection)
          if(!selected||screen.c==null||screen.r||token!==A.a7T())return
          if(rows.every(row=>selected.has(row)===screen.productSelection.has(row)))return
          screen.p({$0(){
            screen.productSelection=selected
            screen.e=screen.v6()
          }})
        }
      }})
    }
    const productImages=Object.fromEntries(Object.entries(data.productImages||{})
      .filter(([row])=>!screen.productSelection||screen.productSelection.has(row)))
    return v.G.window.teklifRenderQuotePdf({...data,productImages,style,showVat,kind})''')
    once('s.push(A.a1b(o,B.a4F,o,!1,!1,l,B.bNT,m,r,t.X7))',
         '''s.push(A.a1b(o,B.a4F,o,!1,!1,l,B.bNT,m,r,t.X7))
if(n.productRows&&n.productRows.length){
  const title="Ürün görselleri ("+n.productSelection.size+"/"+n.productRows.length+")"
  const choose=Object.assign(new A.bco(n),{$0(){n.chooseProductImages()}})
  s.push(A.c3(A.p(title,o,o,o,o,o,o,o,o,o),o,o,o,o,n.r?o:choose,o,o))
}''')
    return source

if __name__ == '__main__':
    import sys
    from pathlib import Path
    src, dst = map(Path, sys.argv[1:])
    dst.write_bytes(patch_products(src.read_text(encoding='utf8')).encode('utf8'))
