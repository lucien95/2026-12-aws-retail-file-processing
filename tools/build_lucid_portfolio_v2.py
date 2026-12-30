"""Build an editable native-shape Lucid Standard Import, matching SignalDesk.
No network or cloud mutations. Generate and inspect before importing.
"""
from pathlib import Path
import json
import html

ROOT=Path(__file__).resolve().parents[1]
GREY="#9AA0A6"; BG="#F2F3F5"; INK="#1B1F23"; ARROW="#5F6368"; AMBER="#E8A317"; WHITE="#FFFFFF"
shapes=[]; lines=[]
def bb(x,y,w,h):return dict(x=x,y=y,w=w,h=h)
def markup(title,sub="",size=16,align="center",mono=False,bold=True):
    family="Menlo" if mono else "Arial"
    return f'<div style="font-family:{family};font-size:{size}px;text-align:{align};color:{INK}">'+("<b>"+html.escape(title)+"</b>" if bold else html.escape(title))+("<br>"+html.escape(sub).replace("\n","<br>") if sub else "")+"</div>"
def container(id,title,x,y,w,h,fill=BG):
    shapes.append(dict(id=id,type="rectangleContainer",boundingBox=bb(x,y,w,h),style={"fill":{"type":"color","color":fill},"stroke":{"color":GREY,"width":1,"style":"solid"},"rounding":6},containerTitle={"text":title},magnetize=True,assistedLayout=False,zIndex=0))
def text(id,title,sub,x,y,w,h,size=16,align="center",mono=False,bold=True):
    shapes.append(dict(id=id,type="text",boundingBox=bb(x,y,w,h),text=markup(title,sub,size,align,mono,bold),zIndex=8))
def box(id,title,sub,x,y,w,h,highlight=False,dashed=False):
    shapes.append(dict(id=id,type="rectangle",boundingBox=bb(x,y,w,h),style={"fill":{"type":"color","color":WHITE},"stroke":{"color":AMBER if highlight else GREY,"width":2 if highlight else 1,"style":"dashed" if dashed else "solid"},"rounding":6},text=markup(title,sub,16),zIndex=6))
def icon(id,klass,title,sub,cx,y,size=80):
    shapes.append(dict(id=id,type="namedShape",className=klass,boundingBox=bb(cx-size/2,y,size,size),text=markup(title,sub,14),zIndex=6))
def endpoint(id,p,arrow=False):return dict(type="shapeEndpoint",shapeId=id,position={"x":p[0],"y":p[1]},style="arrow" if arrow else "none")
def connect(id,a,b,*,ap=(1,.5),bp=(0,.5),label="",accent=False,dashed=False,joints=None,position=.5):
    x=dict(id=id,lineType="straight",endpoint1=endpoint(a,ap),endpoint2=endpoint(b,bp,True),stroke={"color":AMBER if accent else ARROW,"width":1.8 if accent else 1,"style":"dashed" if dashed else "solid"},zIndex=3)
    if joints:x["joints"]=[dict(x=i,y=j) for i,j in joints]
    if label:x["text"]=[dict(text=f'<span style="font-family:Arial;font-size:13px;color:{INK}">{html.escape(label)}</span>',position=position,side="top")]
    lines.append(x)
# Portfolio 16:10 header
shapes.append(dict(id="top-rule",type="rectangle",boundingBox=bb(35,20,1530,3),style={"fill":{"type":"color","color":"#FFB020"},"stroke":{"color":"#FFB020","width":1}},zIndex=6))
text("header","AWS · Retail file processing","",35,31,1530,44,30,"left",True)
text("subtitle","Project 001 · Reference architecture · Planned, not deployed","",35,55,1530,26,16,"left",False,False)

# Deliver in a SignalDesk-style horizontal lane
container("delivery","Delivery · GitHub Actions · keyless",35,137,1530,192)
steps=[
 ("repo","GitHub repository","Terraform + Python"),
 ("gates","PR quality gates","Tests · security scans"),
 ("oidc","OIDC → IAM","Short-lived CI identity"),
 ("sign","Build + AWS Signer","Immutable signed ZIP"),
 ("plan","Terraform saved plan","SHA-256 + approval"),
 ("apply","Apply exact plan","Enforce signed code"),
]
for i,(id,title,sub) in enumerate(steps):box(id,title,sub,65+i*247,186,204,86,highlight=id in ("gates","plan","apply"))
for i in range(5):connect("ci-"+str(i),steps[i][0],steps[i+1][0])
text("delivery-note","Lab controls · $5/month budget alert (not a cap) · deploy → test → collect evidence → approved destroy","",65,285,1470,29,15,"left",False,False)

# Runtime with lighter native region grouping: uploader outside the AWS account.
container("primary","AWS sandbox · Primary region · us-east-1 (N. Virginia)",195,392,1095,518)
container("secondary","Replica · us-east-2",1320,392,245,518)
box("uploader","Retail stores","Synthetic CSV files\nScoped upload identity",35,508,132,100)
container("vpc","Private VPC · two AZs",655,470,295,237,"#FFFFFF")
s3="ArchAmazonSimpleStorageServiceAWS2024"; sqs="ArchAmazonSimpleQueueServiceAWS2024"
icon("input",s3,"Amazon S3","Versioned input · SSE-KMS",278,510,78)
icon("queue",sqs,"Amazon SQS","Standard · 180s visibility",510,510,78)
icon("worker","ArchAWSLambdaAWS2024","AWS Lambda","Python · signed ZIP · 5 concurrent",802,510,78)
icon("ddb","ArchAmazonDynamoDBAWS2024","Amazon DynamoDB","One result / object version · KMS",1148,510,78)
icon("replica",s3,"Amazon S3 replica","Versioned · regional KMS",1442,510,78)
text("vpc-detail","Private subnets in 2 AZs","S3 + DynamoDB gateway endpoints\nNo internet gateway / NAT",670,645,265,48,14)
# Normal request path, amber only for the high-value runtime flow.
connect("upload","uploader","input",label="1. TLS upload",accent=True)
connect("notify","input","queue",label="2. ObjectCreated",accent=True)
connect("poll","queue","worker",label="3. Managed poll",accent=True)
connect("write","worker","ddb",label="5. Conditional PutItem",accent=True)
# Version read and replicated object copy have deliberately separate lanes.
connect("read","worker","input",ap=(0,.15),bp=(1,.15),joints=[(742,521.7),(742,454),(337,454),(337,521.7)],accent=True)
text("read-label","4. Get exact object version via S3 gateway","",330,428,300,24,14,"center",False,False)
connect("crr","input","replica",ap=(.5,0),bp=(.5,0),joints=[(278,415),(1442,415)],dashed=True)
text("repl-label","Asynchronous encrypted object replica","",940,395,330,20,13,"center",False,False)

# Operations and security row, analogous to the SignalDesk monitoring row.
icon("audit",s3,"S3 access logs","Private terminal SSE-S3",278,765,68)
icon("dlq",sqs,"SQS dead-letter queue","5 receives · investigate poison files",510,765,68)
icon("iam","ArchAWSIdentityandAccessManagementAWS2024","IAM + KMS","Least privilege · rotating CMKs",730,765,68)
icon("obs","ArchAmazonCloudWatchAWS2024","CloudWatch + X-Ray","DLQ / queue age alarms · encrypted logs",1148,765,68)
icon("repaudit",s3,"S3 access logs","Private terminal SSE-S3",1442,765,68)
connect("audit-primary","input","audit",ap=(0,.7),bp=(0,.4),joints=[(217,564.6),(217,792.2)],dashed=True)
connect("failed-receives","queue","dlq",ap=(1,.85),bp=(1,.2),joints=[(572,576.3),(572,778.6)],dashed=True)
text("retry-note","Failed messages only","",409,697,205,23,14,"center",False,False)
connect("observe","worker","obs",ap=(1,.85),bp=(0,.4),joints=[(966,576.3),(966,792.2)],dashed=True)
text("observe-label","Logs · traces · VPC flow logs","",971,695,291,24,14,"center",False,False)
connect("audit-replica","replica","repaudit",ap=(1,.7),bp=(1,.4),joints=[(1511,564.6),(1511,792.2)],dashed=True)
text("regional-note","Object replica only","Not application failover",1340,640,205,57,14)
text("runtime-note","At-least-once delivery · hash(bucket/key/version) + conditional write suppresses duplicates · new versions process independently","",210,910,1060,27,14,"center",False,False)
text("budget-footer","Amber: request path   ·   Grey: delivery / operations   ·   Dashed: async / telemetry","",35,930,1530,25,14,"left",False,False)
text("footer","cloudwithlucien · lab · planned","",35,959,1530,25,14,"right",True,False)

doc={"version":1,"documentSettings":{"units":"px"},"pages":[{"id":"architecture","title":"Architecture","settings":{"fillColor":WHITE,"autoTiling":False,"size":{"type":"custom","w":1600,"h":1000}},"shapes":shapes,"lines":lines}]}
ids=[s["id"] for s in shapes]+[l["id"] for l in lines]
assert len(ids)==len(set(ids))
for s in shapes:
    b=s["boundingBox"];assert b["x"]>=0 and b["y"]>=0 and b["x"]+b["w"]<=1600 and b["y"]+b["h"]<=1000,s["id"]
for l in lines:
    assert l["endpoint1"]["shapeId"] in ids and l["endpoint2"]["shapeId"] in ids
path=ROOT/"diagrams/lucid-portfolio-v2.json";path.write_text(json.dumps(doc,indent=2)+"\n")
request={"title":"Project 001 | AWS Retail File Processing — Portfolio Architecture","product":"lucidchart","use_assisted_layout":False,"standard_import_json":json.dumps(doc,separators=(",",":"))}
(ROOT/"out/lucid-portfolio-v2-request.json").write_text(json.dumps(request))
print(f"{path.name}: 1 page, {len(shapes)} shapes, {len(lines)} connectors, {sum(s['type']=='namedShape' for s in shapes)} native AWS service icons")
