from sqlalchemy import String, Integer, ForeignKey, DateTime, Numeric, Boolean, UniqueConstraint
from sqlalchemy.orm import DeclarativeBase, mapped_column
class Base(DeclarativeBase): pass
class User(Base):
 __tablename__='users'
 id=mapped_column(Integer,primary_key=True); username=mapped_column(String(100),unique=True); password=mapped_column(String(300)); role=mapped_column(String(30)); photographer_id=mapped_column(ForeignKey('photographers.id'),nullable=True)
class Customer(Base):
 __tablename__='customers'
 id=mapped_column(Integer,primary_key=True); name=mapped_column(String(120)); email=mapped_column(String(160),unique=True); phone=mapped_column(String(40))
class Photographer(Base):
 __tablename__='photographers'
 id=mapped_column(Integer,primary_key=True); name=mapped_column(String(120)); specialty=mapped_column(String(120)); available=mapped_column(Boolean,default=True)
class Package(Base):
 __tablename__='packages'
 id=mapped_column(Integer,primary_key=True); name=mapped_column(String(120)); price=mapped_column(Numeric(12,2)); duration=mapped_column(Integer)
class Session(Base):
 __tablename__='sessions'
 id=mapped_column(Integer,primary_key=True); customer_id=mapped_column(ForeignKey('customers.id')); photographer_id=mapped_column(ForeignKey('photographers.id')); package_id=mapped_column(ForeignKey('packages.id')); starts_at=mapped_column(DateTime); ends_at=mapped_column(DateTime); status=mapped_column(String(30),default='booked')
class Invoice(Base):
 __tablename__='invoices'
 id=mapped_column(Integer,primary_key=True); session_id=mapped_column(ForeignKey('sessions.id'),unique=True); amount=mapped_column(Numeric(12,2)); paid=mapped_column(Numeric(12,2),default=0)
class Payment(Base):
 __tablename__='payments'
 id=mapped_column(Integer,primary_key=True); invoice_id=mapped_column(ForeignKey('invoices.id')); amount=mapped_column(Numeric(12,2)); reference=mapped_column(String(120),unique=True)
