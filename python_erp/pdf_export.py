import io,os,html
from pathlib import Path

def create_pdf(title,rows):
    import arabic_reshaper
    from bidi.algorithm import get_display
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    from reportlab.platypus import SimpleDocTemplate,Paragraph,Table,TableStyle,Spacer
    from reportlab.lib.styles import ParagraphStyle
    from reportlab.lib import colors
    from reportlab.lib.pagesizes import A4,landscape
    choices=[os.environ.get('HATEN_ARABIC_FONT',''),r'C:\Windows\Fonts\arial.ttf','/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf']
    font=next((Path(p) for p in choices if p and Path(p).is_file()),None)
    if font is None:raise ValueError('ثبّت خطًا عربيًا TTF وحدد HATEN_ARABIC_FONT')
    font_name='HatenArabic'
    if font_name not in pdfmetrics.getRegisteredFontNames():pdfmetrics.registerFont(TTFont(font_name,str(font)))
    style=ParagraphStyle('rtl',fontName=font_name,fontSize=9,leading=15,alignment=2,wordWrap='CJK')
    def paragraph(value):
        text='' if value is None else str(value)
        # Shape each logical line before rendering; user strings are escaped as text.
        shaped='<br/>'.join(html.escape(get_display(arabic_reshaper.reshape(line))) for line in text.split('\n'))
        return Paragraph(shaped,style)
    columns=list(dict.fromkeys(key for row in rows for key in row))
    page=landscape(A4) if len(columns)>5 else A4
    output=io.BytesIO();document=SimpleDocTemplate(output,pagesize=page,rightMargin=28,leftMargin=28,topMargin=30,bottomMargin=36)
    story=[paragraph(title),Spacer(1,18)]
    if columns:
        # Reverse column order so the first logical column appears on the right.
        columns=columns[::-1]
        data=[[paragraph(c) for c in columns]]+[[paragraph(r.get(c,'')) for c in columns] for r in rows]
        table=Table(data,colWidths=[(page[0]-56)/len(columns)]*len(columns),repeatRows=1,hAlign='RIGHT')
        table.setStyle(TableStyle([('BACKGROUND',(0,0),(-1,0),colors.HexColor('#dfefea')),('GRID',(0,0),(-1,-1),.4,colors.HexColor('#ccd6da')),('VALIGN',(0,0),(-1,-1),'TOP'),('TOPPADDING',(0,0),(-1,-1),7),('BOTTOMPADDING',(0,0),(-1,-1),7)]))
        story.append(table)
    else:story.append(paragraph('لا توجد بيانات خلال الفترة المحددة'))
    if title.startswith('سند قيد'):
        story.extend([Spacer(1,30),paragraph('المُعد: ____________________     المراجع: ____________________     المعتمد: ____________________')])
    def footer(canvas,doc):
        canvas.setFont(font_name,8);canvas.drawRightString(page[0]-28,18,f'Haten ERP System | EGP | {doc.page}')
    document.build(story,onFirstPage=footer,onLaterPages=footer)
    return output.getvalue()
