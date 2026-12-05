create or replace function public.is_manager()
returns boolean
language sql
stable
set search_path = public, pg_temp
as $function$
  select coalesce(
    (auth.jwt()->'app_metadata'->>'role') = 'manager'
    and (auth.jwt()->'app_metadata'->>'access_scope') = 'global',
    false
  );
$function$;

create or replace function public.is_branch_manager(p_branch_id uuid)
returns boolean
language sql
stable
set search_path = public, pg_temp
as $function$
  select coalesce(
    (auth.jwt()->'app_metadata'->>'role') = 'manager'
    and (auth.jwt()->'app_metadata'->>'access_scope') = 'branch'
    and exists (
      select 1
      from public.branch_manager_members m
      where m.branch_id = p_branch_id
        and m.user_id = (select auth.uid())
        and m.is_active
    ),
    false
  );
$function$;
