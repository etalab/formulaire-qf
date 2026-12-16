# CLAUDE.md - Formulaire QF

## Commands

- Tests: `bundle exec rspec` (one file or line: `bundle exec rspec spec/path/to/file_spec.rb:LINE`), `bundle exec cucumber`
- Lint: `bundle exec rubocop` (auto-fix: `bundle exec rubocop -A`)
- Security scan: `bundle exec brakeman -q` (run by CI)
- Auto-test on save: `bundle exec guard`
- Booting in development needs the gitignored key `config/credentials/development.key` (`config/master.key` optional). Tests need no key: their fake values are in `config/settings/test.yml`, and the test database is reached over the Unix socket as the OS user.

## Workflow

After each iteration:
1. Run `bundle exec rubocop` and fix any offense
2. Run the relevant specs and features

Commit messages are written in English.

## Code style

- RuboCop with `standard` and `rubocop-rails` (`.rubocop.yml`): double quotes, trailing commas on multiline array and hash literals.
- No comments in code.
- Business logic lives in organizers (`app/organizers/`) and small interactors (`app/interactors/`), never in controllers. Controllers call an organizer or an interactor, then redirect or render.
- Session state is read into `Current` in `SetupCurrentData` only; controllers and views read `Current`, with no instance variable, facade or second holder beside it. Organizers get these values as arguments: a job calls them with no request, so with no `Current`. The code does not follow it yet: `docs/refonte.md` § 6 plans the way there.
- An ordering dependency between controller callbacks: first remove it; else declare them with `before_action` in the order they run, never with `prepend_before_action`.
- `DatapassWebhook::SetupCollectivity` rescues every `StandardError` outside development and test (`Rails.env.local?`) and only reports it to Sentry, so `SetupCollectivityJob` always ends as a success. An error that must leave the job failed in GoodJob, to be retried from there, is raised in the job before the organizer is called.
- A Sentry event someone must act on for each record carries a `fingerprint` with the record's id (e.g. `datapass_id`): with a fixed message alone, Sentry groups every record into one issue and an alert on new issues fires only for the first (#405).
- Data a record needs from its first day (a collectivité's served communes) is computed when the record is created or a field it is computed from changes (a collectivité's `code_cog`); a nightly job only catches changes from outside.
- Tests: RSpec and Cucumber. Do not test ActiveRecord associations, only custom behaviour; keep factories valid instead.
- A search that matches what a person types against outside names (communes, collectivités) is tested, before review, on the shapes of the real list and the ways a person types them: a leading article (Le, La, Les, L'), an abbreviation (St, Ste), a postal code typed with a space.
- Before asserting a request is not made, make the upstream stub return a realistic payload and check the assertion goes red on the old code: an empty body (`stub_hubee_create_subscription` with `body: ""`) lets a guard clause (`return if id.blank?`) skip the path, so the assertion passes for the wrong reason.
- Every file ends with a newline.

## Worktrees

By default, each subject is developed in its own worktree under `worktrees/<name>`, `<name>` being a ticket (`FQF-123`) or a slug for ad hoc work (`hubee-retry`). Do not develop in the main checkout unless asked.

- `bin/setup_worktree.sh [-p port] <name> [branch]`: create `worktrees/<name>` with its own databases and port; `bin/rails s` then needs no `-p`.
- `bin/remove_worktree.sh <name>`: stop its server, remove the worktree, delete the local branch if setup created it, drop its databases. Run it from the main checkout as soon as the PR is merged.

FranceConnect login only works on port 3000 (the only registered callback): use `-p 3000` with the main app stopped to test it.
