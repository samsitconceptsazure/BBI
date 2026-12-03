import os,json,time,uuid,base64,re
import boto3
from boto3.dynamodb.conditions import Key
from botocore.signers import CloudFrontSigner
from datetime import datetime,timezone,timedelta
from cryptography.hazmat.primitives import serialization,hashes
from cryptography.hazmat.primitives.asymmetric import padding
s3=boto3.client('s3'); table=boto3.resource('dynamodb').Table(os.environ['TABLE']); bucket=os.environ['BUCKET']; MAX=50*1024*1024
TYPES={'image/jpeg','image/png','image/webp'}
def response(code,data): return {'statusCode':code,'headers':{'content-type':'application/json','cache-control':'no-store'},'body':json.dumps(data,default=str)}
def items(owner):
    args={'KeyConditionExpression':Key('owner').eq(owner)}; out=[]
    while True:
        r=table.query(**args); out+=r['Items']
        if not r.get('LastEvaluatedKey'): return out
        args['ExclusiveStartKey']=r['LastEvaluatedKey']
def get(owner,id): return table.get_item(Key={'owner':owner,'id':id},ConsistentRead=True).get('Item')
def signed(key,seconds=300):
    pem=boto3.client('ssm').get_parameter(Name=os.environ['KEY_PARAM'],WithDecryption=True)['Parameter']['Value']
    private=serialization.load_pem_private_key(pem.encode(),password=None)
    signer=CloudFrontSigner(os.environ['KEY_ID'],lambda msg:private.sign(msg,padding.PKCS1v15(),hashes.SHA1()))
    return signer.generate_presigned_url('https://'+os.environ['CDN']+'/'+key,date_less_than=datetime.now(timezone.utc)+timedelta(seconds=seconds))
def handler(event,context):
    try: return route(event)
    except (ValueError,KeyError,TypeError): return response(400,{'error':'Invalid request'})
    except Exception as e:
        print(type(e).__name__); return response(500,{'error':'Operation failed; inspect CloudWatch'})
def route(e):
    path=e['rawPath']; method=e['requestContext']['http']['method']; body=json.loads(e.get('body') or '{}'); q=e.get('queryStringParameters') or {}
    if path=='/share' and method=='GET':
        token=q.get('token',''); share=get('SHARE',token)
        if not share or int(share['expires'])<=time.time(): return response(404,{'error':'Expired or invalid share'})
        return response(200,[{'name':i['name'],'url':signed(i['key'],min(300,max(1,int(share['expires']-time.time()))))} for i in items(share['subject']) if i.get('album')==share['album'] and i.get('state')=='ready'])
    owner=e.get('requestContext',{}).get('authorizer',{}).get('jwt',{}).get('claims',{}).get('sub')
    if not owner:return response(401,{'error':'Unauthorized'})
    if path=='/albums' and method=='POST':
        name=str(body['name']).strip()[:120]
        if not name:return response(400,{'error':'Name required'})
        item={'owner':owner,'id':'a-'+uuid.uuid4().hex,'kind':'album','name':name,'customer':str(body.get('customer',''))[:120],'session':str(body.get('session',''))[:120]};table.put_item(Item=item);return response(201,item)
    if path=='/library' and method=='GET':
        data=items(owner); return response(200,{'albums':[i for i in data if i['kind']=='album'],'photos':[i for i in data if i['kind']=='photo' and i['state']=='ready'],'bytes':sum(int(i['size']) for i in data if i['kind']=='photo' and i['state']=='ready')})
    if path=='/upload' and method=='POST':
        album=body['album']; a=get(owner,album); size=int(body['size']); mime=body['type']
        if not a or a['kind']!='album' or mime not in TYPES or not 0<size<=MAX:return response(400,{'error':'Invalid album, type or size'})
        id='p-'+uuid.uuid4().hex; key=f'photos/{owner}/{id}'; item={'owner':owner,'id':id,'kind':'photo','album':album,'key':key,'name':str(body['name'])[:200],'size':size,'type':mime,'state':'pending'};table.put_item(Item=item)
        post=s3.generate_presigned_post(bucket,key,Fields={'Content-Type':mime},Conditions=[{'Content-Type':mime},['content-length-range',1,MAX]],ExpiresIn=300);return response(200,{'id':id,**post})
    if path=='/complete' and method=='POST':
        i=get(owner,body['id']);
        if not i or i.get('state')!='pending':return response(404,{'error':'Pending photo not found'})
        h=s3.head_object(Bucket=bucket,Key=i['key']); raw=s3.get_object(Bucket=bucket,Key=i['key'],Range='bytes=0-15')['Body'].read(); mime=i['type']; valid=(mime=='image/jpeg' and raw.startswith(b'\xff\xd8\xff')) or (mime=='image/png' and raw.startswith(b'\x89PNG\r\n\x1a\n')) or (mime=='image/webp' and raw[:4]==b'RIFF' and raw[8:12]==b'WEBP')
        if not valid or h['ContentLength']!=int(i['size']) or h['ContentType']!=mime:
            s3.delete_object(Bucket=bucket,Key=i['key']);return response(400,{'error':'Image validation failed'})
        i['state']='ready';table.put_item(Item=i);return response(200,i)
    if path=='/photo' and method in ('GET','DELETE','PATCH'):
        i=get(owner,q.get('id',''))
        if not i or i.get('state')!='ready':return response(404,{'error':'Photo not found'})
        if method=='GET':return response(200,{'url':signed(i['key'])})
        if method=='PATCH':i['name']=str(body['name'])[:200];table.put_item(Item=i);return response(200,i)
        r=s3.delete_object(Bucket=bucket,Key=i['key']);i['state']='deleted';i['marker']=r.get('VersionId','');table.put_item(Item=i);return response(200,{'deleted':True})
    if path=='/restore' and method=='POST':
        i=get(owner,body['id']);
        if not i or i.get('state')!='deleted' or not i.get('marker'):return response(404,{'error':'Deleted photo not found'})
        s3.delete_object(Bucket=bucket,Key=i['key'],VersionId=i['marker']);i['state']='ready';table.put_item(Item=i);return response(200,i)
    if path=='/shares' and method=='POST':
        a=get(owner,body['album']);
        if not a or a['kind']!='album':return response(404,{'error':'Album not found'})
        token=uuid.uuid4().hex+uuid.uuid4().hex;table.put_item(Item={'owner':'SHARE','id':token,'subject':owner,'album':a['id'],'expires':int(time.time())+min(86400,max(60,int(body.get('seconds',3600))))});return response(201,{'token':token})
    return response(404,{'error':'Not found'})
