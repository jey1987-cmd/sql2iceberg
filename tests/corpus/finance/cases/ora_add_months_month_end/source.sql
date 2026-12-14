-- Review dates for accounts opened on the last day of a month.
SELECT a.account_id,
       a.opened_on,
       ADD_MONTHS(a.opened_on, 1)   AS plus_1_month,
       ADD_MONTHS(a.opened_on, 6)   AS plus_6_months,
       ADD_MONTHS(a.opened_on, 12)  AS plus_12_months
FROM accounts a
WHERE a.opened_on = LAST_DAY(a.opened_on)
ORDER BY a.opened_on, a.account_id
