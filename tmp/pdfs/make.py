from reportlab.pdfgen import canvas
from reportlab.pdfbase import pdfmetrics as fm
from reportlab.pdfbase.ttfonts import TTFont
from reportlab.lib.utils import simpleSplit,ImageReader
from reportlab.lib.colors import HexColor
import glob
for n,f in [('R','Regular'),('B','Bold')]:fm.registerFont(TTFont(n,'/Library/Fonts/OpenSans-'+f+'.ttf'))
fm.registerFont(TTFont('G','/System/Library/Fonts/Supplemental/Georgia.ttf'))
out='output/pdf/Beretta_1947.pdf'
c=canvas.Canvas(out,pagesize=(612,792));c.setTitle('Pietro Beretta | Escopeta paralela de calibre 16 | 1947')
green='#163C35';ink='#272F2B';gold='#89542C';paper='#FAF7EF'
def box(x,y,w,h,col):
 c.setFillColor(HexColor(col));c.rect(x,792-y-h,w,h,fill=1,stroke=0)
def t(x,y,s,z=11,f='R',col=ink):
 c.setFillColor(HexColor(col));c.setFont(f,z);c.drawString(x,792-y,s)
 if x+fm.stringWidth(s,f,z)>580: print('edge',s)
def p(x,y,w,s,z=11,l=16):
 for line in simpleSplit(s,'R',z,w):t(x,y,line,z);y+=l
 return y
def photo(n,x,y,w,h,a=0,u=.5,v=.5,k=1):
 path=glob.glob('.codex-attachments/*/*/293%d.jpg'%n)[0];W,H=ImageReader(path).getSize()
 rw,rh=(H,W) if a else (W,H);s=max(w/rw,h/rh)*k
 c.saveState();b=c.beginPath();b.rect(x,792-y-h,w,h);c.clipPath(b,stroke=0)
 c.translate(x+w/2+(w-rw*s)*(u-.5),792-y-h/2+(rh*s-h)*(v-.5));c.rotate(a);c.drawImage(path,-W*s/2,-H*s/2,W*s,H*s);c.restoreState()
def page(n,title,sub):
 box(0,0,612,792,paper);t(38,36,'GARDONE VAL TROMPIA     /     ITALIA',9,'B',green);t(474,36,'CALIBRE 16     /     1947',9,'B',green)
 for y in (48,745):box(38,y,536,1,'#BCA787')
 t(38,766,'PIETRO BERETTA     /     FICHA FOTOGRÁFICA',8,'B',gold);t(536,766,'0%d  /  03'%n,8,'B',gold)
 t(38,94,title,32,'G',green);t(39,120,sub,12,'B',gold)
def head(x,y,s):t(x,y,s,16,'G',green)
page(1,'Pietro Beretta','Escopeta paralela italiana   /   Calibre 16   /   Año de prueba 1947')
photo(48,38,140,536,244,90,.5,.24)
photo(50,38,392,536,137,90,.36,.43,1.34)
box(38,545,536,66,green);t(54,582,'PRECIO SOLICITADO',11,'B',paper);t(352,588,'$30,000 MXN',27,'G',paper)
head(38,644,'Identificación probable');head(318,644,'Estado de conservación')
p(38,666,251,'Familia Beretta 410 Piccione. Destacan la paloma en la palanca, los dos gatillos y la culata inglesa de empuñadura recta. La variante exacta sigue por confirmar.',10.6,15)
p(318,666,256,'Se observan desgaste del pavón y zonas de oxidación en el metal. El estado mecánico y el interior de los cañones quedan pendientes de revisión profesional.',10.6,15)
c.showPage()
page(2,'Las marcas de la escopeta','Qué revelan los punzones y las cifras grabadas en el metal')
for i,(n,a,h,s) in enumerate([
(37,-90,'1947 y FINITO','Junto al año se distingue FINITO bajo una corona. Es la marca italiana de prueba final del arma terminada. El año indica cuándo se probó la pieza, sin precisar la fecha de fabricación ni la de venta.'),
(42,0,'Pietro Beretta y PSF','La inscripción del cañón permite leer el apellido Beretta y la referencia a Gardone. Las letras PSF corresponden a polvere senza fumo, la expresión italiana para pólvora sin humo.'),
(38,0,'Calibre 16 y recámaras','El número 16 aparece junto a la báscula. La cifra 70 bajo la inscripción CAM indica una longitud nominal de recámara de 70 mm. La marca de peso de los cañones parece indicar 1 370 gramos.'),
(47,90,'La báscula y el grabado','La báscula es el cuerpo metálico que une la culata con los cañones. Se aprecian volutas, una cenefa de círculos y un motivo en forma de sol alrededor del tornillo del eje.')]):
 y=145+146*i;photo(n,38,y,237,133,a,.50,[.55,.57,.57,.5][i],[1.15,1,1.18,1.1][i]);head(294,y+20,h);p(294,y+43,276,s,10.8,15.4)
t(38,730,'Los punzones documentan pruebas históricas. La seguridad actual requiere una revisión profesional.',9,'B',gold)
c.showPage()
page(3,'La pista de la paloma','La familia 410 y la tradición armera de Val Trompia')
photo(46,38,141,258,182,0,.5,.99,1.65);photo(44,304,141,270,182,-90,.52,.5,1.16)
t(38,339,'Paloma en la palanca de apertura',9,'B',gold);t(304,339,'Báscula abierta y perfil de los grabados',9,'B',gold)
head(38,370,'¿410 o 410E?')
p(38,393,536,'Piccione significa «paloma» en italiano. La pequeña ave de color plateado en la palanca y el estilo del grabado apuntan a la familia 410. En la madera del guardamanos también se lee 410, aunque podría ser una marca de montaje. El calibre de esta pieza es 16.',11,16)
p(38,454,536,'La letra E distingue la versión con expulsores automáticos de la que lleva extractores manuales. La paloma es una pista, pero por sí sola no permite confirmar la variante. Ambas pertenecen a una serie de escopetas con martillos internos.',11,16)
box(38,507,536,107,'#EDE5D5');head(52,533,'Una historia que comenzó con 185 cañones')
p(52,555,506,'El primer registro escrito de la actividad de la familia Beretta data de 1526. La República de Venecia pagó 296 ducados a Bartolomeo Beretta por 185 cañones de arcabuz. Cuando se estampó 1947 en esta escopeta, ya habían pasado 421 años desde aquella venta.',10.5,14.5)
t(38,639,'FUENTES DE CONSULTA    /    ENLACES',9,'B',gold)
for i,(s,url) in enumerate([
('Beretta   /   Historia de la casa y de Gardone Val Trompia, pág. 7','https://service.beretta.com/site/assets/BePlanet/bilancio_di_sostenibilita/D02_Beretta_Bilancio_di_Sostenibilita_R2_EN_WEB.pdf#page=7'),
('Cacciando   /   Historia y características de las series 409, 410 y 411','https://www.cacciando.com/index.php?Itemid=434&catid=42%3Agruppo-1-cani-da-pastore-e-bovari-esclusi-bovari-svizzeri&id=386%3Acane-da-pastore-belga&option=com_content&view=article'),
('Italian Proofmarks   /   Guía de punzones italianos','https://www.shotguns.se/html/italy.html'),
('Diario Oficial de la Federación   /   Reglamento federal, artículo 82','https://sidof.segob.gob.mx/notas/docFuente/5804497')]):
 y=656+i*16;t(38,y,s,9.5,'R',green);c.linkURL(url,(38,792-y-3,440,792-y+11),relative=0)
t(38,731,'Toda transmisión de propiedad queda sujeta a los permisos y trámites aplicables en México.',9,'B',gold)
c.save()
