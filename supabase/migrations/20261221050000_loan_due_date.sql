-- When the user expects a personal loan to be paid back.
alter table public.transactions
  add column loan_due_on date,
  add constraint transactions_loan_due check (
    loan_due_on is null or loan = 'lent'
  );
