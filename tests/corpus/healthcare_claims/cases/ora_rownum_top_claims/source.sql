-- The ten largest paid claims, the pre-12c Oracle way: sort in an inline view, then cut with ROWNUM.
SELECT t.claim_id, t.member_id, t.claim_class, t.paid_amount
FROM (
    SELECT l.claim_id, l.member_id, l.claim_class, l.paid_amount
    FROM (
        SELECT x.claim_id, x.member_id, x.claim_class, x.paid_amount, x.status, x.is_deleted,
               ROW_NUMBER() OVER (PARTITION BY x.claim_id ORDER BY x.loaded_at DESC, x.claim_row_id DESC) AS rn
        FROM claims x
    ) l
    WHERE l.rn = 1
      AND NOT l.is_deleted
      AND l.status = 'paid'
    ORDER BY l.paid_amount DESC NULLS LAST, l.claim_id
) t
WHERE ROWNUM <= 10
