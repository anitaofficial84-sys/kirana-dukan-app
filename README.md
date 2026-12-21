# Dukan

Offline-first kirana retailer app for product inventory, billing, customer khata, supplier purchases, expenses and business reports.

## Retailer billing & POS
- Search products by name or saved barcode, scan a product barcode into the cart, and adjust quantities before checkout.
- Product GST rates are configured per item. GST is calculated on the discounted taxable value and added to the bill total; prices are treated as GST-exclusive. Existing products default to 0%, so confirm applicable rates with an accountant.
- Apply fixed-rupee or percentage bill discounts.
- Record Cash, UPI or Credit. Partial cash/UPI receipts create a customer-linked outstanding balance. UPI entries are manually recorded and are not verified by a payment gateway.
- Rapid repeated checkout taps are guarded in the UI. Bills have unique local IDs and remain in sales history.
- Full bill cancellation / return restores stock and the original batch allocations, keeps an audit record, and reverses any remaining customer due. Any money received must be refunded outside the app; the cancelled bill records the refund amount for reconciliation. Partial item returns are not yet supported.
- Receipts can be reviewed, shared as text, or printed/exported as PDF through Android system services.

## Customer khata
- Customer balances and transaction history are stored locally. Credit entries and received payments are retained in the ledger.
- Customer payments can be tagged Cash, UPI or Bank and are allocated to oldest outstanding bills first; overpayments are blocked. Older unlinked payments remain unchanged in the ledger; invoice-balance display applies them FIFO to the oldest eligible bill without rewriting original records.
- Customers with billing or ledger history cannot be deleted, protecting accounting records. Edit their details instead.

## Supplier & purchase
- Add suppliers, record product purchases, supplier bill references, purchase cost, optional batch/expiry details and amount paid.
- Purchases increase item stock and create supplier payable/payment ledger entries. Purchase cost updates the item's weighted-average cost for future profit estimates.
- Supplier payments are allocated to oldest outstanding purchase entries first. A purchase entry currently records one product line; use the same supplier bill number for additional products on the same invoice.

## Business reports & assistant
- Reports show completed sales, saved gross-profit estimates, expenses, estimated net profit, customer/supplier outstanding balances and product units sold over the last 30 days.
- Profit is an estimate based on item cost available when the sale was recorded; items without a cost price are excluded. It is not a tax or accounting statement.
- The Smart Business Assistant shows rule-based alerts for low sellable stock, expired/near-expiry batches, customer/supplier dues and missing cost prices. It does not use predictive AI or external data.

## Offline, backup and limitations
Core inventory, billing, khata, supplier, purchase, expense and report data is stored on the device and works offline. Barcode scanning requires the camera. Sharing and printing use Android system services. No payment gateway, e-invoice, GST return filing, automatic tax lookup, cloud sync, automatic WhatsApp reminders or partial-item returns are provided.

Report tab > Copy backup copies a backup to the clipboard. Restore from clipboard replaces current data after confirmation. The backup format remains backward-compatible with older Dukan backups and includes supplier, purchase and expense records. Keep an independent copy of backups.
