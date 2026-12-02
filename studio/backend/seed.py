import os
from sqlalchemy import select
from db import SessionLocal
from models import *
from main import hashpw
with SessionLocal() as s:
 if not s.scalar(select(User.id).limit(1)):
  ph=Photographer(name='Asha Kumar',specialty='Portrait',available=True); s.add(ph); s.flush()
  s.add_all([Customer(name='Demo Customer',email='demo@example.invalid',phone='0000000000'),Package(name='Portrait session',price=1500,duration=60)])
  for role in ('admin','receptionist','photographer'):
   s.add(User(username=role,password=hashpw(os.environ[role.upper()+'_PASSWORD']),role=role,photographer_id=ph.id if role=='photographer' else None))
  s.commit()
