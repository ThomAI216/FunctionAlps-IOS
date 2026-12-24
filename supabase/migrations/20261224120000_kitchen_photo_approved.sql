-- The owner approved the text "Photos of your kitchen" (kitchen_photo_ai v1, fr + en) in writing, 2026-12-24. Not yet read by a lawyer.
-- Only the drafts of that version are touched. The photos also need the secret KITCHEN_PHOTO_ENABLED=true.
set local lock_timeout = '5s';
update public.consent_definitions
   set review_status = 'approved', approved_by = 'Thomas Convent — operator, FunctionAlps', approved_at = now(),
       approval_note = 'Approved by the owner in writing, 2026-12-24. Not yet read by a lawyer.'
 where consent_key = 'kitchen_photo_ai' and version = 'v1' and review_status = 'draft_pending_legal_review' and superseded_at is null;
