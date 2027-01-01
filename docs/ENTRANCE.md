# The entrance and the discovery

Owner, 2027-01-01: "this is a private beta app. Either they can access a very basic demo … without any data behind, and not collecting their data.
And otherwise they can click on the code." Members who were here before never see it.

## The door
- `Features/Entrance/EntranceView`: the door, the code, the demo. `EntranceDemo` is four invented screens, each marked "Example": no read, no write, no account.
- The server decides (`supabase/migrations/20270101120000_app_access_codes.sql`): `app_code_check` before there is an account, `member_redeem_code` and
  `member_app_entry` once the member is known (`EntranceService.pass`, called by `MemberGateView` right after the member is resolved).
- A code carries its group (`beta`, `family`, `client`, `guest`), what it opens, its number of places, an end, and whether the fourteen days start.
  The people of a group see the same app today; what is special for each is still to be decided by the owner.
- **Closing the door**: `update app_access_door set closed_from = now()`, once the build that knows the door is with everybody who needs it. NULL = open.
  Members created before that moment, and everybody the practice gave access to, come in without a code.
- When the server cannot be asked, whoever was in before stays in; a new account waits.
- A new code: one row in `app_access_codes` (capitals, digits, hyphen; `active = true`).

## The discovery
`Features/Onboarding/DiscoveryView`, rules in `Core/Onboarding/DiscoveryLogic`. Orbi writes; the sentences are fixed, no model. Figures (age, height, weight, sex,
activity: what the energy estimate needs), the usual week, the goals, the hour of waking. What the record holds is filled in. The week, the goals and the hour are
saved as day 1's answers (in progress), so the questionnaire does not ask them again. Nothing is filled with an invented value.
The old screens (`OnboardingFlowView`) stay in the code until the owner has approved the new ones.

## The woven Orbi
`DesignSystem/Weave`: fourteen threads, one per day, over and under in turn (tested). During the discovery the first thread is the progress bar.
