
# New Python/Streamlit implementation

The new prompt replaces the React/Supabase requirements. Active new implementation: python_erp/. Old code is retained only for migration/reference; archive/react-supabase is the Git checkpoint. Existing remote data and Cloudflare deployments have not been deleted or migrated.

Run from python_erp: pip install -r requirements.txt, python bootstrap_admin.py, streamlit run app.py. Run tests: python -m unittest discover -s tests.

Implemented: SQLite schema, 4-level starter chart, PBKDF2-SHA256 password hashing, server-side role checks, strict manager project checks in entry services, balanced drafts, manager posting, fiscal-lock enforcement and basic UI.

Incomplete: inventory weighted-average operations, attachments, chat, admin settings, full statements, reports/printing and migration of existing data. SQLite must remain server-side; it has no PostgreSQL RLS. Do not expose database files or use this incomplete version for production accounting.

Cloudflare static Workers cannot host this Streamlit/SQLite service. Deploy the Docker service on a persistent server with the /data volume. The old frontend is still deployed until replaced separately.

Inventory update: item setup, receipt/issue drafts, weighted-average costing and atomic posting implemented. Changed issue costs require a new draft. Sales/rental workflow and inventory unposting remain pending. Local Streamlit URL: http://127.0.0.1:8501. Create a local administrator with bootstrap_admin.py; Supabase accounts are not imported.

Latest additions: isolated role-tagged chat (manual refresh), administrator user setup and activation, project budgets/lock dates, audit listing, dated trial balance, initial income/comprehensive income/balance sheet summaries and running ledger. Excel export sanitizes spreadsheet formulas; printable HTML supports browser PDF. Dedicated Arabic PDF engine/font embedding is not implemented. Cash flow, equity changes, attachments, full COA management, backup UI, consolidated reporting and specialized KPI dashboards remain incomplete. Tests: 23 passing cases (includes inherited shared core cases), plus Streamlit login smoke check.

Attachments: JPG/PNG/PDF upload with signature/size checks, project-scoped download and image preview; managers may attach to their own drafts only. Backup: admin-only consistent SQLite snapshot plus registered attachments ZIP. Backup integrity was checked by reopening the snapshot. Attachment deletion, inline PDF viewing, restore UI and antivirus scanning are not implemented. Test suite: 29 cases including inherited core checks.

Journal administration: admin-only draft description editing, optimistic version checks, soft deletion, unposting and reposting with retained journal number. Stock unposting only permits the most recent movement for an item and reverses balances transactionally. Full line editing remains pending. Attachment removal is admin-only, respects fiscal locks, audits prior metadata and retains the physical file for recovery. Registered-file backups exclude removed attachments. Test suite: 37 cases including inherited common checks, plus login smoke.

Draft line editor added for administrators: date, description, accounts and arbitrary balanced lines, optimistic version checks, old/new period locks and before/after audit. Stock-linked drafts must be deleted and recreated through the stock screen. 44 test cases pass (includes inherited shared core checks); login smoke passes.

Dashboard update: financial KPI cards, Plotly chart, five-project comparison and unified chat access for admin/owner. Added preliminary equity roll-forward and account-detail notes. Authenticated smoke test now exercises all six admin screens, and fixed sqlite3.Row option serialization discovered by that test. 44 unit cases pass. Still incomplete: indirect cash flows, closing-entry semantics, specialized operational metrics, full IFRS presentation, PDF engine/font embedding, restore workflow, role login throttling, full chart editing and consolidated eliminations. This is not a completed production ERP.

Chart administration added: 4-level parent/prefix validation, category and cash-flow metadata, activation and safe deletion prevention for accounts with children or journal activity. Trial balance now displays opening debit/credit, period debit/credit and closing debit/credit separately in the UI and Excel export. 53 cases pass (includes inherited shared tests), all six authenticated admin screens pass smoke checks. Cash-flow classification metadata alone does not implement the indirect cash-flow statement.

## استعادة النسخة الاحتياطية (خارج التطبيق)

أداة الاستعادة لا تعمل على قاعدة الإنتاج إلا بطلب صريح. أوقف Streamlit أولًا. افحص النسخة:

```powershell
cd python_erp
python restore_backup.py C:\Backups\haten-erp-backup.zip
```

بعد نجاح الفحص، ومع توقف جميع عمليات التطبيق التي تستخدم نفس القاعدة:

```powershell
python restore_backup.py C:\Backups\haten-erp-backup.zip --apply --server-stopped
```

ستطلب الأداة بيانات مدير محلي وتحتفظ بنسخة قبل الاستعادة في recovery بجوار مجلد البيانات. تفحص مسارات ZIP وحجم الفك وسلامة SQLite والعلاقات والمخطط والمرفقات. لم تُنفذ استعادة فعلية على بيانات المستخدم؛ اختبارات الفحص فقط ناجحة. يجب تجربة الاستعادة الكاملة على نسخة منفصلة قبل اعتمادها تشغيليًا.

Income statement expanded to operating revenue, cost, gross profit, selling/admin costs, other income, EBIT, finance, tax and net result. Financial analysis tab adds current ratio, gross/net margins, liabilities/assets and cash/assets using Decimal arithmetic. Undefined ratios display blank. Categories use existing account prefixes; specialized business metrics and indirect cash flow are still pending. 59 tests pass; six authenticated admin screens pass smoke checks.

Opening balances: admin-only flag in entry creation, restricts accounts to assets/liabilities/equity, rejects openings dated after existing posted operational entries, and separates opening balances from period movement in trial balance and ledger. Existing historical data is not reclassified automatically.

Bookings for atelier/pitch: project-scoped resource intervals, overlap rejection in BEGIN IMMEDIATE, adjacent bookings allowed, admin cancellation audited and fiscal-lock aware, role-isolated listing, hours KPI and Excel/HTML exports. Resource must first be defined as an item. Values are contractual amounts, not recognized revenue or received deposits; journal postings remain separate. Utilization capacity, peak-hour schedules and automatic revenue recognition are not implemented.

PDF: direct ReportLab export uses Arabic shaping/BiDi and embedded TTF, Windows Arial or Linux DejaVu (Docker installs fonts-dejavu-core); override via HATEN_ARABIC_FONT. Reports keep Excel and printable HTML. Official journal voucher export includes date, description, status and signature placeholders. 77 cases pass and six admin screens pass. PDF structure/font presence checked programmatically; mixed-direction text and page layout still require visual acceptance.

Indirect cash-flow report added: net profit, adjustment for profit/loss on wholly noncash entries, classified noncash balance movements from cash-affecting entries, opening/closing cash and reconciliation. Cash accounts are 1710/1720. Missing classifications remain visible and prevent a completion indication. Complex mixed cash/noncash journals require manual review; numeric reconciliation does not prove correct economic classification. 86 cases pass including inherited common cases; six authenticated screens smoke-tested.
