-- How a decision was taken, when it was not one person reading one card: "by delegation", for instance. Additive.
alter table public.supplement_decisions add column if not exists note text check (char_length(note) <= 300);
comment on column public.supplement_decisions.note is 'Null = decided on the review desk by the person who signed. Otherwise how it was decided.';
