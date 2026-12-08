-- Money Penny – osiokohtaiset käyttöoikeudet (Investor ja Sales)
-- Aja tämä kerran: Supabase → SQL Editor → New query → liitä → Run.
-- Nykyiset käyttäjät saavat automaattisesti molemmat osiot, joten mikään ei muutu ennen kuin rajaat jonkun.

-- 1) Kaksi oikeutta käyttäjälistaan
alter table public.mp_members add column if not exists can_investor boolean not null default true;
alter table public.mp_members add column if not exists can_sales    boolean not null default true;

-- 2) Saako kirjautunut käyttäjä käsitellä tätä tietotyyppiä?
--    Investor-osio: sijoittajat, kierros, sijoittajatehtävät, palaverit, aikajana ja historia.
--    Sales-osio: sidosryhmät, niiden palaverit ja seurannat, kaupat, tarjoukset ja myynnin seurannat.
--    Tiimilista (team) näkyy kaikille, joilla on oikeus jompaankumpaan osioon.
--    Tuntemattomat tietotyypit vaativat molemmat oikeudet.
create or replace function public.mp_can(coll text)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select exists (
    select 1 from public.mp_members m
    where lower(m.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
      and case
        when coll in ('investors','discussions','tasks','milestones','meetings','activity','round') then m.can_investor
        when coll in ('stakeholders','shlog','shtasks','shmeetings','deals','offers','dealtasks','deallog') then m.can_sales
        when coll = 'team' then (m.can_investor or m.can_sales)
        else m.can_investor and m.can_sales
      end
  );
$$;

-- 3) Korvataan vanhat säännöt osiokohtaisilla
drop policy if exists "members read"   on public.mp_docs;
drop policy if exists "members insert" on public.mp_docs;
drop policy if exists "members update" on public.mp_docs;
drop policy if exists "members delete" on public.mp_docs;
drop policy if exists "section read"   on public.mp_docs;
drop policy if exists "section insert" on public.mp_docs;
drop policy if exists "section update" on public.mp_docs;
drop policy if exists "section delete" on public.mp_docs;
create policy "section read"   on public.mp_docs for select to authenticated using (public.mp_can(collection));
create policy "section insert" on public.mp_docs for insert to authenticated with check (public.mp_can(collection));
create policy "section update" on public.mp_docs for update to authenticated using (public.mp_can(collection)) with check (public.mp_can(collection));
create policy "section delete" on public.mp_docs for delete to authenticated using (public.mp_can(collection));

-- 4) Esimerkkejä (poista rivin alusta -- ja vaihda osoite):
-- Uusi käyttäjä vain Sales-osioon:
--   insert into public.mp_members (email, can_investor, can_sales) values ('myyja@ioxio.com', false, true);
-- Uusi käyttäjä vain Investor-osioon:
--   insert into public.mp_members (email, can_investor, can_sales) values ('cfo@ioxio.com', true, false);
-- Rajaa olemassa olevalta käyttäjältä Investor-osio pois:
--   update public.mp_members set can_investor = false where email = 'kollega@ioxio.com';
-- Tarkista kaikkien oikeudet:
--   select email, can_investor, can_sales from public.mp_members order by email;

-- ===================================================================
-- 5) Projects-osio ja projektikohtainen jakaminen (lisätty myöhemmin)
--    can_projects = pääsy Projects-osioon, is_admin = näkee kaikki projektit.
--    Muut näkevät vain projektit, joiden jäsenlistalla (members) heidän sähköpostinsa on.
alter table public.mp_members add column if not exists can_projects boolean not null default true;
alter table public.mp_members add column if not exists is_admin boolean not null default false;

create or replace function public.mp_can_doc(coll text, doc jsonb)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select case
    when coll in ('projects','ptasks','pbudget','pactuals') then exists (
      select 1 from public.mp_members m
      where lower(m.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
        and m.can_projects
        and (
          m.is_admin
          or (coll = 'projects' and coalesce(doc -> 'members', '[]'::jsonb) ? lower(m.email))
          or (coll <> 'projects' and exists (
                select 1 from public.mp_docs p
                where p.collection = 'projects' and p.id = doc ->> 'projectId'
                  and coalesce(p.data -> 'members', '[]'::jsonb) ? lower(m.email)))
        )
    )
    else public.mp_can(coll)
  end;
$$;

drop policy if exists "section read"   on public.mp_docs;
drop policy if exists "section insert" on public.mp_docs;
drop policy if exists "section update" on public.mp_docs;
drop policy if exists "section delete" on public.mp_docs;
drop policy if exists "doc read"   on public.mp_docs;
drop policy if exists "doc insert" on public.mp_docs;
drop policy if exists "doc update" on public.mp_docs;
drop policy if exists "doc delete" on public.mp_docs;
create policy "doc read"   on public.mp_docs for select to authenticated using (public.mp_can_doc(collection, data));
create policy "doc insert" on public.mp_docs for insert to authenticated with check (public.mp_can_doc(collection, data));
create policy "doc update" on public.mp_docs for update to authenticated using (public.mp_can_doc(collection, data)) with check (public.mp_can_doc(collection, data));
create policy "doc delete" on public.mp_docs for delete to authenticated using (public.mp_can_doc(collection, data));

-- Esimerkkejä:
--   Ylläpitäjä (näkee kaikki projektit):  update public.mp_members set is_admin = true where email = 'kirsi.ylarinne@ioxio.com';
--   Ei pääsyä Projects-osioon:            update public.mp_members set can_projects = false where email = 'kollega@ioxio.com';

-- ===================================================================
-- 6) Projektibudjetti (pbudget = budjettirivit, pactuals = toteumat) noudattaa
--    samaa projektikohtaista rajausta kuin aikataulu (lisätty kohdan 5 funktioon).
--    Rajapintanäkymät muille järjestelmille (Supabase REST: /rest/v1/mp_api_projects jne.).
--    security_invoker = käyttöoikeudet ovat samat kuin sovelluksessa.
create or replace view public.mp_api_projects with (security_invoker = true) as
  select id, data->>'name' as name, data->>'status' as status,
         nullif(data->>'customerId','') as customer_id, nullif(data->>'dealId','') as deal_id,
         data->>'owner' as project_lead, nullif(data->>'start','')::date as start_date,
         nullif(data->>'end','')::date as planned_end, nullif(data->>'rate','')::numeric as hourly_rate, updated_at
  from public.mp_docs where collection = 'projects';
create or replace view public.mp_api_budget_lines with (security_invoker = true) as
  select id, data->>'projectId' as project_id, data->>'type' as type, data->>'category' as budget_line,
         nullif(data->>'planned','')::numeric as planned, nullif(data->>'rate','')::numeric as hourly_rate,
         data->>'notes' as notes, updated_at
  from public.mp_docs where collection = 'pbudget';
create or replace view public.mp_api_budget_actuals with (security_invoker = true) as
  select id, data->>'projectId' as project_id, nullif(data->>'lineId','') as budget_line_id, data->>'type' as type,
         nullif(data->>'date','')::date as date, nullif(data->>'hours','')::numeric as hours,
         nullif(data->>'rate','')::numeric as hourly_rate, nullif(data->>'amount','')::numeric as amount,
         nullif(data->>'status','') as status, nullif(data->>'ref','') as reference,
         data->>'person' as person_or_supplier, data->>'description' as description, updated_at
  from public.mp_docs where collection = 'pactuals';
revoke all on public.mp_api_projects, public.mp_api_budget_lines, public.mp_api_budget_actuals from anon;
grant select on public.mp_api_projects, public.mp_api_budget_lines, public.mp_api_budget_actuals to authenticated;

-- ===================================================================
-- 7) Network-osio: kumppanit, neuvonantajat, julkinen sektori ym. (kategoria muu kuin Customer)
--    näkyvät kaikille Money Pennyn käyttäjille. Asiakkaat (Customer) ja niiden
--    keskustelut, seurannat ja palaverit näkyvät vain Sales-oikeudella.
create or replace function public.mp_can_doc(coll text, doc jsonb)
returns boolean
language sql stable security definer
set search_path = public
as $$
  select case
    when coll in ('projects','ptasks','pbudget','pactuals') then exists (
      select 1 from public.mp_members m
      where lower(m.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
        and m.can_projects
        and (
          m.is_admin
          or (coll = 'projects' and coalesce(doc -> 'members', '[]'::jsonb) ? lower(m.email))
          or (coll <> 'projects' and exists (
                select 1 from public.mp_docs p
                where p.collection = 'projects' and p.id = doc ->> 'projectId'
                  and coalesce(p.data -> 'members', '[]'::jsonb) ? lower(m.email)))
        )
    )
    when coll in ('stakeholders','shlog','shtasks','shmeetings') then exists (
      select 1 from public.mp_members m
      where lower(m.email) = lower(coalesce(auth.jwt() ->> 'email', ''))
        and (m.can_investor or m.can_sales or m.can_projects)
        and (
          m.can_sales
          or (case when coll = 'stakeholders' then coalesce(doc ->> 'category','') <> 'Customer'
              else coalesce((select s.data ->> 'category' from public.mp_docs s
                             where s.collection = 'stakeholders' and s.id = doc ->> 'shId'), '') <> 'Customer'
              end)
        )
    )
    else public.mp_can(coll)
  end;
$$;
