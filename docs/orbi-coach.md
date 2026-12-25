# Orbi the coach

Owner, 2026-12-25: "I need it to be a fully autonomous health coach, ask relevant and proactive coaching with proactive questions … Very important and strict guardrails."

**What it is.** Orbi speaks first. He asks what matters to the person, helps them choose one small step, comes back to it a few days later, and changes it with them when it does not fit. He does this by
himself: nobody of the team has to start it. **What it is not.** He concludes nothing about their health, and he changes nothing without a tap.

## Who decides what
| | Decided by | Why |
|---|---|---|
| When he speaks first, about what, in which words | code (`orbi/coach.ts`), every sentence fixed, in four languages | nobody asked him anything at that moment, so nothing a model could invent may stand there |
| What follows a tapped answer | code | no model, no cost, the same for everyone |
| Their own words | the ordinary road: barriers → model → checks (`docs/orbi.md`) | he has to understand them |
| The next question after their own words | code | a model may not open a new subject by itself |
| Keeping, sending, adding | the person, with a tap | |

## What he opens with (the first that is true)
| Topic | When | Then |
|---|---|---|
| `coach_back` | nothing logged for 7 days | something small · what matters · "let me tell you" |
| `coach_goal` | no goal kept | three questions: what to change, what would be different, what gets in the way → kept in their words → one card of the action bank |
| `coach_follow.<action>` | an action is 2 to 6 days old, or was left aside | going well · not that easy (too long, wrong moment, I forget, no wish to) · not started · does not suit me |
| `coach_signal.<signal>` | they told him themselves 3 low days of the last 5: rest, energy, calm, mood. **Never digestion.** Its own switch | look at the evenings or days together (his ordinary curious questions) · write to the team |
| `coach_week` | Sunday from 17:00, Monday before noon | what they liked · what to make easier |
| `coach_check` | the goal is two weeks old | still · something else · done |
| `coach_keep.<action>` | their own action, 10 of the last 14 days | keep · add something · enough |

The morning before 10:30 belongs to the night and the evening from 20:00 to the day: until they told it, he asks nothing of this.

## The barriers
1. **Rhythm** (`RHYTHM`, tested): one question at a time; two openings a day at most; none from 22:00 to 6:00; "Not now" is always there and holds for the day; after three in a week he leaves three days
   between; "Quieter" = every third day; "Not at all" = the server is not even asked. No word about what was not answered.
2. **After words that need a person** (emergency, harming oneself, eating disorder): the fixed answer with 144, 143, 112; nothing leaves the phone; **no question and no reminder of his for 7 days**.
3. **Never his subject:** a symptom, digestion, weight, a figure, a lab value, a medicine, pregnancy, hours without food (cards about them are never proposed by him, whatever the bank holds).
   A goal about weight, an illness or a medicine is not written down; he says once that it is better shared with a person of the team, and asks about their days.
4. **Prescribed actions** (`habits.source` other than `self_initiated`, or from a care plan): never made smaller, moved or dropped by him. He prepares a letter; they send it or not.
5. **No conclusion.** An answer chooses the next question, one card or a letter. No score, no stage, no cause, no "your afternoons are better since". Counts only of what they did, never of what they missed.
6. **No pressure.** `pushes()` drops a sentence of the model with "you must", "no excuses", "you failed"… in four languages; the fixed ones are tested against the same list.
7. **Names** of actions go into his sentence only when they hold no dose, no condition, no code (`safeName`).
8. **The reminder** is off until they switch it on; it says "I have a question for you" and nothing else.
9. **What is kept.** The goal is a note in `orbi_contexts` (their row, seen, corrected and deleted in "What Orbi knows"), only when the memory's own consent holds (`mayRemember`); without it he asks for no goal.
   Which questions stood there and when: on the phone only (`OrbiCoachStore`), gone at sign-out.
10. **Off for everybody at once:** secret `ORBI_COACH=off`.

Tests: `supabase/functions/orbi/tests/coach.test.ts` (a model that answers with doses, diagnoses and weight goals included), `Tests/Core/OrbiCoachTests.swift`, `Tests/Services/OrbiCoachModelTests.swift`.

## The contract (`acts_version` 7)
`{mode: "coach", locale, time_zone, coach: {asked: [{topic, on, answer: yes|not_now|seen}], style: usual|quiet}}` → `{mode: "coach", coach: null | {topic, text, choices, step, of}, later: "YYYY-MM-DD" | null}`. No model,
not counted. `coach: null` = he only greets. An answer is an ordinary request with `thread: {topic, step, asking: true, said, shown, key?}`; a reply with another `topic` begins a new thread whose `said` holds
the words just sent. `later` = the next day he will have something, for the one reminder; never because of how they feel.

## On the phone
`OrbiModel+Coach` asks once when he opens; the question stands large in the place of the greeting, the microphone may be open: a tap or their own words answer. `OrbiCoachChoice` (Profile → What Orbi knows): as a
coach, quieter, not at all, and the reminder. Screenshots: `orbi-coach`, `orbi-coach-follow`, `orbi-coach-next`, `orbi-coach-end` (commit tag `[coach-screens]`).

## Before a member gets it
Today it answers the owner's account only (as Orbi himself). For everybody else, in this order:
1. The clinical team reads and approves every fixed sentence (`everySentence()` in `coach.ts`: English and French first).
2. The regulatory reading (MDCG 2019-11, CLINICAL `AI_WELLNESS_REGULATORY_ARCHITECTURE`): habits, goals and follow-up are coaching; **`coach_signal` opens because of how they said they felt**, which is
   nearer to the line. It has its own secret, `ORBI_COACH_SIGNALS`, and stays off until that reading.
3. The consent text that names a lasting memory (`20261224150000_orbi_memory_consent_draft.sql`), else he keeps no goal.
4. Secrets `ORBI_OPEN=true` (Orbi), then `ORBI_COACH=true`.
