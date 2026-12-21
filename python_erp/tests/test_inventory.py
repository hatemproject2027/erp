import test_core
from inventory_engine import add_item,list_items,issue_cost
from accounting_engine import save_entry,post_entry
class InventoryTests(test_core.CoreTests):
 def test_stock_posts_atomically(self):
  item=add_item(self.db,3,1,'حديد','طن')
  entry=save_entry(self.db,1,1,'2026-12-21','purchase',self.lines,stock={'item_id':item,'direction':'in','quantity_milli':2000,'value_cents':10025})
  self.assertEqual(list_items(self.db,1,1)[0]['quantity_milli'],0)
  post_entry(self.db,1,entry)
  self.assertEqual(list_items(self.db,1,1)[0]['value_cents'],10025)
 def test_weighted_cost(self):
  self.assertEqual(issue_cost(3000,10000,1000),3333)
  self.assertEqual(issue_cost(3000,10000,3000),10000)
 def test_short_stock(self):
  with self.assertRaises(ValueError):issue_cost(1000,10000,2000)
 def test_manager_cannot_create_item(self):
  with self.assertRaises(PermissionError):add_item(self.db,1,1,'x','unit')

