-- Default the manager console to branch 1 and keep branch 2 available but not dispatching until staffed.
alter table public.branches alter column dispatch_enabled set default false;
update public.branches
set dispatch_enabled = case when code = 'branch_1' then true else false end
where code in ('branch_1','branch_2','tehranpars');
