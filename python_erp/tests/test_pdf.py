import io,unittest
from pypdf import PdfReader
from pdf_export import create_pdf
class PDFTests(unittest.TestCase):
 def test_arabic_pdf(self):
  content=create_pdf('ميزان المراجعة',[{'الحساب':'الخزنة','المبلغ':'100.25'},{'الحساب':'عميل <script>','المبلغ':'0.00'}])
  self.assertTrue(content.startswith(b'%PDF'))
  reader=PdfReader(io.BytesIO(content))
  self.assertGreaterEqual(len(reader.pages),1)
  self.assertIn('/Font',reader.pages[0]['/Resources'])
 def test_empty_pdf(self):self.assertEqual(len(PdfReader(io.BytesIO(create_pdf('تقرير',[]))).pages),1)
