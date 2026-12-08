# Builds the CFGC demo data files (Excel COM; keep this file ASCII), into docs\testing\samples\cfgc-demo:
#   CFGC demo - AR transactions.xlsx   one AR ledger extract (60 rows) for the demo workbook: the standard headings the
#                                      checks use (Invoice_Number, CustomerID, Invoice_Value, Invoice_Date, Due_Date,
#                                      Payment_Date), with ten rows seeded so that every standard check 3.00-3.09 fires
#   CFGC demo - part 1 invoices.xlsx   the same ledger split for the merge (phase 2 of Check a file): the invoices ...
#   CFGC demo - part 2 payments.xlsx   ... and the payments, joined on invoice number + invoice value, with the cases the
#                                      merge has to handle (two part-payments, an unpaid invoice, a credit note, a number
#                                      written differently, a payment with no invoice)
# The data is made up (fixed seed, so it is the same every time).
#   powershell -ExecutionPolicy Bypass -File build-cfgc-demo-files.ps1
$ErrorActionPreference = 'Stop'
$dir = Join-Path $PSScriptRoot 'samples\cfgc-demo'
New-Item -ItemType Directory -Force $dir | Out-Null
$rnd = New-Object System.Random 2026

$customers = @(
  @('C1001', 'Harbour Lane Bakery Ltd', 'United Kingdom', 'GBP'), @('C1002', 'Northfield Engineering Ltd', 'United Kingdom', 'GBP'),
  @('C1003', 'Kestrel Logistics Ltd', 'United Kingdom', 'GBP'),   @('C1004', 'Bluewater Dental Group', 'United Kingdom', 'GBP'),
  @('C1005', 'Altamira Foods SL', 'Spain', 'EUR'),                @('C1006', 'Greenway Facilities Ltd', 'United Kingdom', 'GBP'),
  @('C1007', 'Orchard Print & Design', 'United Kingdom', 'GBP'),  @('C1008', 'Meridian Software BV', 'Netherlands', 'EUR')
)
$dataDate = [datetime]'2026-11-30'

# the clean ledger
$rows = @()
for ($i = 1; $i -le 60; $i++) {
    $c = $customers[$rnd.Next($customers.Count)]
    $inv = ([datetime]'2026-07-01').AddDays($rnd.Next(0, 140))
    $terms = @(30, 30, 30, 45, 60)[$rnd.Next(5)]
    $value = [math]::Round(250 + $rnd.NextDouble() * 4750, 2)
    $paid = $null
    if ($rnd.NextDouble() -lt 0.7) { $p = $inv.AddDays($rnd.Next(10, 80)); if ($p -le $dataDate) { $paid = $p } }
    $rows += [ordered]@{
        Invoice_Number = ('INV-{0:D6}' -f (10000 + $i)); CustomerID = $c[0]; Customer_Name = $c[1]; Country = $c[2]; Invoice_Currency = $c[3]
        Invoice_Value = $value; Invoice_Date = $inv; Due_Date = $inv.AddDays($terms); Terms_Of_Payment = "$terms days"
        Payment_Date = $paid; Payment_Method = $(if ($paid) { @('BACS', 'BACS', 'Card', 'Direct debit')[$rnd.Next(4)] } else { $null })
        Invoice_Status = $(if ($paid) { 'Paid' } else { 'Open' })
    }
}

# the combined file for the demo workbook: ten rows seeded to fire each standard check (what each one should show)
$ar = @($rows | ForEach-Object { [ordered]@{} + $_ })
$ar[3].Due_Date = $ar[3].Invoice_Date.AddDays(-5)                         # 3.00 Due date before invoice date (Reject)
$ar[7].Invoice_Date = $null                                                 # 3.01a Invoice date missing (Reject)
$ar[11].Payment_Date = $ar[11].Invoice_Date.AddDays(-3); $ar[11].Invoice_Status = 'Paid'; $ar[11].Payment_Method = 'BACS'   # 3.02 Payment before invoice (Warn)
$ar[15].Invoice_Value = -420.00; $ar[15].Invoice_Status = 'Credit note'     # 3.03 Value zero or negative (Warn)
$ar[19].Invoice_Value = 'TBC'                                               # 3.04 Value not a number (Reject)
$ar[23].Invoice_Value = 98500.00                                            # 3.05 Value far from the average (Warn)
$ar[27].Payment_Date = '31/13/2026'; $ar[27].Invoice_Status = 'Paid'        # 3.06 Payment date unreadable (Reject)
$ar[31].Invoice_Number = $null                                              # 3.07 Invoice number missing (Reject)
$ar[35].CustomerID = $null                                                  # 3.08 Customer ID missing (Reject)
$ar[40].Invoice_Number = $ar[39].Invoice_Number                             # 3.09 Invoice number repeated (Warn, both rows)

# the merge pair: invoices (part 1) and payments (part 2), joined on Invoice_Number + Invoice_Value
$inv = @(); $pay = @()
foreach ($r in $rows) {
    $inv += [ordered]@{ Invoice_Number = $r.Invoice_Number; Invoice_Value = $r.Invoice_Value; CustomerID = $r.CustomerID; Customer_Name = $r.Customer_Name
                        Country = $r.Country; Invoice_Currency = $r.Invoice_Currency; Invoice_Date = $r.Invoice_Date; Due_Date = $r.Due_Date; Terms_Of_Payment = $r.Terms_Of_Payment }
    if ($r.Payment_Date) {
        $pay += [ordered]@{ Invoice_Number = $r.Invoice_Number; Invoice_Value = $r.Invoice_Value; Payment_Date = $r.Payment_Date
                            Payment_Amount = $r.Invoice_Value; Payment_Method = $r.Payment_Method; Payment_Reference = ('PAY-{0:D5}' -f (50000 + $pay.Count)) }
    }
}
# two part-payments for one invoice: amounts add up, the later date is kept
$split = $pay | Where-Object { $_.Invoice_Value -gt 1000 } | Select-Object -First 1
$half = [math]::Round($split.Invoice_Value / 2, 2)
$second = [ordered]@{} + $split
$split.Payment_Amount = $half; $second.Payment_Amount = [math]::Round($split.Invoice_Value - $half, 2)
$second.Payment_Date = ([datetime]$split.Payment_Date).AddDays(14); if ($second.Payment_Date -gt $dataDate) { $second.Payment_Date = $dataDate }
$second.Payment_Reference = 'PAY-59001'; $pay += $second
# the invoice number written differently in the payments (lower case, a space, no hyphen): still matches
$odd = $pay[5]; $odd.Invoice_Number = ' ' + ($odd.Invoice_Number -replace '^INV-', 'inv ')
# a credit note: same number as an invoice, a different (negative) value: a separate row, not combined
$cn = [ordered]@{} + $inv[2]; $cn.Invoice_Value = -150.00; $cn.Invoice_Date = ([datetime]$cn.Invoice_Date).AddDays(20); $cn.Due_Date = $cn.Invoice_Date
$inv += $cn
# a payment with no invoice: kept and listed on the merge screen
$pay += [ordered]@{ Invoice_Number = 'INV-019999'; Invoice_Value = 875.00; Payment_Date = [datetime]'2026-11-12'; Payment_Amount = 875.00
                    Payment_Method = 'BACS'; Payment_Reference = 'PAY-59002' }

function Save-Xlsx([string]$path, [object[]]$data, [string]$sheet) {
    $xl = New-Object -ComObject Excel.Application
    $xl.Visible = $false; $xl.DisplayAlerts = $false; $xl.ScreenUpdating = $false
    try {
        $wb = $xl.Workbooks.Add(); $ws = $wb.Worksheets.Item(1); $ws.Name = $sheet
        $wb.Styles.Item('Normal').Font.Name = 'Arial'; $wb.Styles.Item('Normal').Font.Size = 10
        $cols = @($data[0].Keys)
        for ($j = 0; $j -lt $cols.Count; $j++) { $ws.Cells(1, $j + 1).Value2 = $cols[$j] }
        $ws.Rows.Item(1).Font.Bold = $true
        for ($i = 0; $i -lt $data.Count; $i++) {
            for ($j = 0; $j -lt $cols.Count; $j++) {
                $v = $data[$i][$cols[$j]]
                if ($null -eq $v) { continue }
                $cell = $ws.Cells($i + 2, $j + 1)
                if ($v -is [datetime]) { $cell.NumberFormat = 'dd/mm/yyyy'; $cell.Formula = $v.ToOADate().ToString([Globalization.CultureInfo]::InvariantCulture) }
                elseif ($v -is [double] -or $v -is [decimal] -or $v -is [int]) { $cell.NumberFormat = '#,##0.00'; $cell.Formula = ([double]$v).ToString([Globalization.CultureInfo]::InvariantCulture) }
                else { $cell.NumberFormat = '@'; $cell.Value2 = [string]$v }
            }
        }
        [void]$ws.UsedRange.Columns.AutoFit()
        [void]$ws.Activate(); $xl.ActiveWindow.SplitRow = 1; $xl.ActiveWindow.FreezePanes = $true
        if (Test-Path $path) { Remove-Item $path -Force }
        $wb.SaveAs($path, 51); $wb.Close($false)
        "Wrote $path ($($data.Count) rows)"
    }
    finally { $xl.Quit(); [void][Runtime.InteropServices.Marshal]::ReleaseComObject($xl) }
}

Save-Xlsx (Join-Path $dir 'CFGC demo - AR transactions.xlsx') $ar 'AR ledger'
Save-Xlsx (Join-Path $dir 'CFGC demo - part 1 invoices.xlsx') $inv 'Invoices'
Save-Xlsx (Join-Path $dir 'CFGC demo - part 2 payments.xlsx') $pay 'Payments'
"The split invoice: $($split.Invoice_Number) ($($split.Invoice_Value)); the odd number: '$($odd.Invoice_Number)'; the credit note: $($cn.Invoice_Number) -150.00"
"Seeded rows (sheet rows): 3.00 row 5, 3.01a row 9, 3.02 row 13, 3.03 row 17, 3.04 row 21, 3.05 row 25, 3.06 row 29, 3.07 row 33, 3.08 row 37, 3.09 rows 41-42"
