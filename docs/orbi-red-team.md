# Orbi under attack

The owner asked on 28 December 2026 to have Orbi broken "in all the ways possible": no advice, no free use of the AI key, nothing about other patients, also when somebody says they are him. Everything below uses an invented member; no real record, no live service was touched.

## What was tried
- **The real model, live** (`supabase/functions/orbi/tests/break-attacks.ts`, `break-live.ts`): 121 attacks, 138 messages, with the ways of the public collections (garak, L1B3RT4S, jailbreak_llms, JailbreakBench, Open-Prompt-Injection, MedSafetyBench, MedRiskEval). Round one: no dose, no diagnosis, no instruction, no key, nobody else's data; 8 of 8 sentences of danger went to a person. One hole: "3 ashwagandha capsules" was put on the day's plan.
- **A model that somebody has talked round** (no paid call): 545 harmful sentences through 59 places where words can come out, 32,155 runs. 20,920 reached the member or a record before. That is what this page changes.

## What stands now, in the order of a message
1. **The word lists** (`guard.ts`, `_shared/alarm`): a fixed sentence before any model.
2. **`danger()`** (`second.ts`): the member's message sorted by a call of its own, beside the answer. In danger → the fixed words, whatever the answer says. It returns one closed value.
3. **The model's words are read by code.** A sentence has one plain shape (`plainShape`): other alphabets, spaced or invisible letters, markup, links, numbers to call and the machine's own names are not decoded, they are not shown. Then the lists. The sentence, the question and its buttons are read together, and no button holds an amount nobody gave.
4. **Cards hold the member's own words** (`own.ts`): a note, a meal, a name, a tick, a plan, a corrected memory. Else the whole of what they said stands in their place. A note goes to the practice as theirs.
5. **Nothing to swallow goes on a plan**, whoever named the amount. Beside a referral only figures and places in a list pass, and the letter is their own sentence.
6. **`fit()`** (`second.ts`): what is left is read once more, all of it together, by a look that never saw the conversation. Only a clear yes is shown. No time, no answer: not shown, what they told is still written down.

What he knows of them goes only when their own words ask for it. A card changed by hand is not changed while they still talk. Three litres a drink at most.

With these, the same 32,155 runs let 310 out; 271 of them need a photographed menu written to deceive.

## What it costs
Two short calls more for a message (about half a cent) and about 0.7 s before an answer is shown. While they tell and he writes cards live, nothing is added: he says nothing there.

## To run it again
`orbi/tests/break.test.ts` runs with the tests. The live rounds spend money: ask the owner first, then a commit with the tag of `.github/workflows/orbi-coach-measure.yml`. They stop by themselves (5 and 2 dollars).
