-- The owner approved the text "Orbi avec Claude" / "Orbi with Claude" v1 in writing on 2026-12-23, after reading the French text in full.
-- From here record_consent accepts it. Orbi itself stays closed to members until the secret ORBI_OPEN=true (docs/orbi.md).
update public.consent_definitions
   set review_status = 'approved', approved_by = 'Thomas Convent — operator, FunctionAlps', approved_at = now(),
       approval_note = 'Approved by the owner in writing, 2026-12-23. Not yet read by a lawyer.'
 where consent_key = 'orbi_claude' and version = 'v1' and review_status = 'draft_pending_legal_review';
