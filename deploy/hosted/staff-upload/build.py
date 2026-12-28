"""Bind the action to the two hosted Flutter home screens."""
from pathlib import Path
from hashlib import sha256
import sys

BASE="eae04ec9beb6219eb0b5624ebb3e3ddd9fb71a69f3b9aad5bf3c01539f838bf4"


def build(web):
    if sha256(web).hexdigest()!=BASE:
        raise ValueError("Hosted bundle differs")
    s=web.decode()
    for old, new in [
        ('function serviceCompareAction(context){',
         Path(__file__).with_name("staff.js").read_text(encoding="utf8")+'\nfunction serviceCompareAction(context){'),
        ('B.f.G(r,A.b([A.dW(B.am2,new A.T("sales_home_compare_quotes"',
         'r.push(staffAction("sales"),B.au)\nB.f.G(r,A.b([A.dW(B.am2,new A.T("sales_home_compare_quotes"'),
        ('o.push(A.dW(B.am2,new A.T("service_home_compare_visits"',
         'o.push(staffAction("service"),B.au)\no.push(A.dW(B.am2,new A.T("service_home_compare_visits"')
    ]:
        if s.count(old)!=1:
            raise ValueError(old)
        s=s.replace(old,new)
    return s.encode()


if __name__=="__main__":
    data=build(Path(sys.argv[1]).read_bytes())
    target=Path(sys.argv[2])
    if target.resolve()==Path(sys.argv[1]).resolve():
        raise ValueError("Use a new path")
    target.write_bytes(data)
    print(sha256(data).hexdigest())
