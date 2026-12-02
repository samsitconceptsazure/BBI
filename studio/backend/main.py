import os, hashlib, secrets, hmac, jwt
from datetime import datetime, timedelta, timezone
from decimal import Decimal
from fastapi import FastAPI, Depends, HTTPException, Query
from fastapi.security import HTTPBearer
from pydantic import BaseModel, Field
from sqlalchemy import select, func, or_, cast, String
from sqlalchemy.exc import IntegrityError
from db import db
from models import *
app=FastAPI(title='SamsITConcepts Studio API',root_path='/api')
key=os.environ['JWT_SECRET']; bearer=HTTPBearer()
def hashpw(p,s=None):
 s=s or secrets.token_hex(16); return s+':'+hashlib.pbkdf2_hmac('sha256',p.encode(),s.encode(),600000).hex()
class Login(BaseModel):
 username:str; password:str
@app.post('/login')
def login(p:Login,s=Depends(db)):
 u=s.scalar(select(User).where(User.username==p.username))
 if not u or not hmac.compare_digest(u.password,hashpw(p.password,u.password.split(':')[0])): raise HTTPException(401,'Invalid credentials')
 return {'token':jwt.encode({'sub':str(u.id),'exp':datetime.now(timezone.utc)+timedelta(hours=4)},key,algorithm='HS256'),'role':u.role}
def user(t=Depends(bearer),s=Depends(db)):
 try: u=s.get(User,int(jwt.decode(t.credentials,key,algorithms=['HS256'])['sub']))
 except (jwt.PyJWTError,ValueError,KeyError): raise HTTPException(401,'Invalid token')
 if not u: raise HTTPException(401,'Unknown user')
 return u
def require(u,*roles):
 if u.role not in roles: raise HTTPException(403,'Forbidden')
def serialize(o): return {c.name:getattr(o,c.name) for c in o.__table__.columns}
def commit(s):
 try: s.commit()
 except IntegrityError: s.rollback(); raise HTTPException(409,'Duplicate or referenced record')
class CustomerIn(BaseModel):
 name:str=Field(min_length=1,max_length=120); email:str=Field(min_length=3,max_length=160); phone:str=Field(max_length=40)
class PhotographerIn(BaseModel):
 name:str=Field(min_length=1,max_length=120); specialty:str=Field(max_length=120); available:bool=True
class PackageIn(BaseModel):
 name:str=Field(min_length=1,max_length=120); price:Decimal=Field(gt=0,max_digits=12,decimal_places=2); duration:int=Field(gt=0,le=1440)
class Booking(BaseModel):
 customer_id:int; photographer_id:int; package_id:int; starts_at:datetime
class Pay(BaseModel):
 invoice_id:int; amount:Decimal=Field(gt=0,max_digits=12,decimal_places=2); reference:str=Field(min_length=1,max_length=120)
class Status(BaseModel):
 status:str
@app.get('/health')
def health(s=Depends(db)):
 s.execute(select(1)); return {'status':'ok'}
entities={'customers':Customer,'photographers':Photographer,'packages':Package,'sessions':Session,'invoices':Invoice,'payments':Payment}
@app.get('/dashboard')
def dashboard(u=Depends(user),s=Depends(db)):
 require(u,'admin','receptionist'); return {'customers':s.scalar(select(func.count(Customer.id))), 'sessions':s.scalar(select(func.count(Session.id))), 'invoiced':s.scalar(select(func.coalesce(func.sum(Invoice.amount),0))), 'revenue':s.scalar(select(func.coalesce(func.sum(Invoice.paid),0)))}
@app.get('/records/{kind}')
def records(kind:str,q:str='',page:int=Query(1,ge=1),limit:int=Query(10,ge=1,le=100),u=Depends(user),s=Depends(db)):
 m=entities.get(kind)
 if not m: raise HTTPException(404)
 stmt=select(m)
 if u.role=='photographer':
  if kind!='sessions': raise HTTPException(403)
  stmt=stmt.where(Session.photographer_id==u.photographer_id)
 if q: stmt=stmt.where(or_(*[cast(c,String).ilike('%'+q+'%') for c in m.__table__.columns]))
 total=s.scalar(select(func.count()).select_from(stmt.subquery())); rows=s.scalars(stmt.order_by(m.id.desc()).offset((page-1)*limit).limit(limit)).all(); return {'items':[serialize(r) for r in rows],'total':total}
def register(kind,model,schema,roles):
 def create(p:schema,u=Depends(user),s=Depends(db)):
  require(u,*roles); o=model(**p.model_dump()); s.add(o); commit(s); return serialize(o)
 def update(id:int,p:schema,u=Depends(user),s=Depends(db)):
  require(u,*roles); o=s.get(model,id)
  if not o: raise HTTPException(404)
  for k,v in p.model_dump().items(): setattr(o,k,v)
  commit(s); return serialize(o)
 app.post('/'+kind)(create); app.put('/'+kind+'/{id}')(update)
register('customers',Customer,CustomerIn,('admin','receptionist'))
register('photographers',Photographer,PhotographerIn,('admin',))
register('packages',Package,PackageIn,('admin',))
@app.post('/sessions')
def book(p:Booking,u=Depends(user),s=Depends(db)):
 require(u,'admin','receptionist'); ph=s.scalar(select(Photographer).where(Photographer.id==p.photographer_id).with_for_update()); pkg=s.get(Package,p.package_id)
 if not ph or not ph.available or not pkg or not s.get(Customer,p.customer_id): raise HTTPException(400,'Invalid or unavailable selection')
 start=p.starts_at.astimezone(timezone.utc).replace(tzinfo=None) if p.starts_at.tzinfo else p.starts_at; end=start+timedelta(minutes=pkg.duration)
 if s.scalar(select(Session.id).where(Session.photographer_id==ph.id,Session.status!='cancelled',Session.starts_at<end,Session.ends_at>start).limit(1)): raise HTTPException(409,'Overlapping booking')
 o=Session(customer_id=p.customer_id,photographer_id=ph.id,package_id=pkg.id,starts_at=start,ends_at=end,status='booked'); s.add(o); s.flush(); s.add(Invoice(session_id=o.id,amount=pkg.price,paid=0)); commit(s); return serialize(o)
@app.patch('/sessions/{id}')
def status(id:int,p:Status,u=Depends(user),s=Depends(db)):
 require(u,"admin","receptionist","photographer")
 o=s.scalar(select(Session).where(Session.id==id).with_for_update())
 if not o: raise HTTPException(404)
 if u.role=='photographer' and (o.photographer_id!=u.photographer_id or p.status!='completed'): raise HTTPException(403)
 if o.status!='booked' or p.status not in ('completed','cancelled'): raise HTTPException(400,'Invalid transition')
 if p.status=='cancelled':
  inv=s.scalar(select(Invoice).where(Invoice.session_id==id).with_for_update())
  if inv.paid: raise HTTPException(409,'Paid booking cannot be cancelled in this lab')
  inv.amount=0
 o.status=p.status; commit(s); return serialize(o)
@app.post('/payments')
def pay(p:Pay,u=Depends(user),s=Depends(db)):
 require(u,'admin','receptionist'); inv=s.scalar(select(Invoice).where(Invoice.id==p.invoice_id).with_for_update())
 if not inv or inv.paid+p.amount>inv.amount: raise HTTPException(400,'Invalid invoice or overpayment')
 o=Payment(**p.model_dump()); s.add(o); inv.paid+=p.amount; commit(s); return serialize(o)
