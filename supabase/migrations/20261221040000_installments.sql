-- A card purchase paid in installments (BAC "Minicuotas"): the bank charges
-- it over `installments` months, so the app spreads it as spending over
-- those months instead of counting the whole amount when it happened. The
-- card's balance still owes the full amount.

alter table public.transactions
  add column installments smallint,
  add constraint transactions_installments check (
    installments is null
    or (installments between 2 and 60
        and direction::text = 'expense'
        and loan is null)
  );
