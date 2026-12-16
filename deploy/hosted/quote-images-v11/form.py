"""Hosted 2026.12.16.1 form bindings. Reject changed anchors during build."""
def bind(main, once):
    for start, end, source in (
        ('return A.bCl(n,o,c,p,a,b,m,s,q,r,', '},\n$S:818}', 'a0.h(0,"show_image")'),
        ('return A.bEA(new A.a4(new A.aN(j,', '},\n$S:909}', 'a.showImage'),
    ):
        left = main.index(start)
        row = main[left:main.index(end, left)]
        main = once(main, row, 'return Object.assign(' + row[7:] + ',{showImage:' + source + '!==false})')
    main = once(main, 'r.f.a.a,r.r.a.a,r.x])}return B.f.aM(h,',
                'r.f.a.a,r.r.a.a,r.x,r.showImage!==false])}return B.f.aM(h,')
    anchor = 's.j(0,"vat_rate",A.nd(a.r.a.a,20))'
    main = once(main, anchor, anchor + '\ns.j(0,"show_image",a.showImage!==false)')
    anchor = 'f=t.p\ne=A.b([],f)\nif(j.Q!=null)'
    return once(main, anchor, """{
 const item=i
 const toggle=Object.assign(new A.bbF(),{$0(){item.showImage=item.showImage===false;j.at.$0()}})
 const label=item.showImage===false?"Görsel gizli":"Görsel açık"
 const control=A.c3(A.p(label,l,l,l,l,l,l,l,l,l),l,l,l,l,toggle,l,l)
 o=A.a3(A.b([o,control],t.p),B.I,l,B.r,B.a8,0,B.z)
}
"""+anchor)
