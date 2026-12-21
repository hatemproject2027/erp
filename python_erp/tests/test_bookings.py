import test_core
from inventory_engine import add_item
from bookings import create_booking,list_bookings,cancel_booking
class BookingTests(test_core.CoreTests):
 def setUp(self):
  super().setUp();self.item=add_item(self.db,3,5,'ملعب 1','ساعة')
 def book(self,start='2026-12-21T18:00',end='2026-12-21T19:00'):
  return create_booking(self.db,3,5,self.item,start,end,'عميل','100.00')
 def test_overlap_and_adjacent(self):
  self.book()
  with self.assertRaises(ValueError):self.book('2026-12-21T18:30','2026-12-21T19:30')
  self.book('2026-12-21T19:00','2026-12-21T20:00')
  self.assertEqual(len(list_bookings(self.db,2,5)),2)
 def test_cancel_releases_slot(self):
  b=self.book();cancel_booking(self.db,3,b);self.book()
 def test_owner_cannot_book(self):
  with self.assertRaises(PermissionError):create_booking(self.db,2,5,self.item,'2026-12-21T18:00','2026-12-21T19:00','client','100')
 def test_manager_isolation(self):
  with self.assertRaises(PermissionError):list_bookings(self.db,1,5)
