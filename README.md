# Dukan

Simple shop manager for kirana stores: sell, track customer credit, manage items and see daily reports.

## Get the app
Open the **Releases** page of this repo and download `app-release.apk` from the latest build.

Every build is signed with the same permanent key, so a new APK installs over the old one and your data stays.

## Retailer billing & POS
- Search products by name or saved barcode, scan a product barcode into the cart, and adjust quantities before checkout.
- Product GST rates are configured per item in **Items → Edit → GST rate %**. Existing products default to 0%; confirm the applicable rate with your accountant. GST is calculated on the discounted taxable value and added to the bill total (prices are treated as GST-exclusive).
- Apply a fixed-rupee or percentage bill discount. Discount is allocated proportionally across cart lines for tax and profit calculations.
- Record Cash, UPI, or Credit payments. Partial cash/UPI receipts can leave a customer-linked credit balance; cash overpayment shows change to return.
- UPI selection records the amount entered by the shopkeeper; it does not initiate or verify a UPI transfer and is not connected to a payment gateway.
- Saved bills remain in the app's local sales history. Open **Today's sales → Bill** to review, share a text receipt, or print/export a PDF receipt through Android's print/share services.
- Stock is checked before a sale is saved. Expired batches remain excluded, FEFO batch deduction is preserved, and undo restores the original batch allocations and removes any bill-linked credit entry.
- Sales, item tax settings, bill totals, payment method, discounts, and receipts are stored in the existing local backup data.

## Offline and limitations
Core cart, stock, sales, credit ledger, discount, tax calculation and saved bill history work locally/offline. Barcode scanning requires the device camera. Sharing and printing use Android system services and may require a compatible app, printer or network. No card/UPI gateway, e-invoice, GST return filing, automatic GST-rate lookup, or cloud sync is provided. The shopkeeper is responsible for setting correct product tax rates and confirming payment receipt before recording it.

## Back up your data
Report tab > Copy backup, then paste it into a WhatsApp chat with yourself or Notes. To restore, copy that text and tap Restore from clipboard.
