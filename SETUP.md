# Project Portfolio – setup and how it links to Money Penny

## What it is
A detailed project tool, hosted next to Money Penny on GitHub Pages. It uses the **same Supabase project, login and data** as Money Penny, so there is no sync. Whatever is saved shows up in Money Penny right away.

| Portfolio tool (detail) | Stored as (Money Penny collection) | What Money Penny shows |
|---|---|---|
| Projects (with calendar tag, planned hours, rate, members) | `projects` | Project list and status |
| Deliveries, milestones, phases (dates, planned hours, progress, owner) | `ptasks` | Gantt / timeline |
| Booked hours (person, date, delivery, note, calendar event) | `pactuals` with `type: "hours"` | Hours and cost actuals per project |

New fields the portfolio tool adds (Money Penny ignores them safely): `code`, `plannedHours`, `defaultRate`, `rates` on projects; `code`, `plannedHours` on deliveries; `personEmail`, `taskId`, `source`, `calEventId` on hours.

Access follows Money Penny's existing rules: people need **project access** in `mp_members`, and they see and book only on projects where their email is in **Members**. Admins see everything.

## Views
- **Portfolio**: all projects, hours booked vs planned, next delivery, late items.
- **Project page**: delivery timeline, deliveries with planned vs booked hours, hours by person, hours log, team and rates.
- **Deliveries**: every open delivery and milestone across projects, grouped as late / next 14 days / later.
- **My hours**: weekly timesheet (click a cell to add or edit). You can also view a colleague's week.
- **From calendar**: reads your Google Calendar week, ticks events with a tag, and books them with one click. Each event is booked once only.
- **Book time** on a delivery creates a tagged work block in your Google Calendar.

## Calendar tags
Put the tag in square brackets anywhere in the event title:
- `[HELSA] Weekly status` → books to the project HELSA
- `[HELSA-API] Design session` → books straight to that delivery

You set tags under *Edit project* and *Edit delivery*. Untagged events can still be assigned from the dropdown.

## Setup (one time)
1. **Publish the page.** Add `index.html` to the GitHub repo that hosts Money Penny, in a folder like `portfolio/`, then commit. It will be at `https://<account>.github.io/<repo>/portfolio/`. On the same domain, people already signed in to Money Penny stay signed in.
2. **Allow the sign-in link.** Go to Supabase → Money Penny project → Authentication → URL Configuration → Redirect URLs, and add the page URL from step 1.
3. **Turn on Google Calendar** (needed for "From calendar" and "Book time"):
   1. Open console.cloud.google.com and pick or create a project.
   2. Go to APIs & Services → Library → enable **Google Calendar API**.
   3. Set up the OAuth consent screen with user type **Internal** (ioxio.com Workspace), so no Google review is needed.
   4. Go to Credentials → Create credentials → **OAuth client ID** → type *Web application*. Under Authorized JavaScript origins, add `https://<account>.github.io`.
   5. Copy the client ID into `GOOGLE_CLIENT_ID` at the top of `index.html` and commit.
4. **Add people.** Pirkka is in the Money Penny team list but **not yet in `mp_members`**, so Pirkka can't sign in until added with project access.

## Try it without signing in
Open the page with `?demo` at the end of the URL, for example `.../portfolio/?demo`. It runs with sample data and a sample calendar. Nothing is saved.
