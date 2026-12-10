-- Veli portalından Merve Asistan'a aktarım için dışa aktarma sorgusu.
--
-- Yalnızca okur (select), veritabanında hiçbir şeyi değiştirmez.
-- Supabase → SQL Editor → bu dosyanın tamamını yapıştır → Run.
-- Sonuçtaki tek hücreyi "Download CSV" (ya da hücreyi kopyalayıp bir
-- .json dosyasına yapıştırarak) indir. Dosyada çocukların sağlık bilgileri
-- vardır: uygulamaya aktardıktan sonra sil, kimseyle paylaşma.

select json_build_object(
  'format', 'veli-portal-export',
  'version', 1,
  'exported_at', now(),

  'children', (
    select coalesce(json_agg(json_build_object(
      'id', c.id,
      'first_name', c.first_name,
      'last_name', c.last_name,
      'birth_date', c.birth_date,
      'status', c.status,
      'diagnosis_tags', c.diagnosis_tags,
      'started_at', c.started_at,
      'default_fee', c.default_fee,
      'created_at', c.created_at
    ) order by c.created_at, c.id), '[]')
    from children c
  ),

  'guardians', (
    select coalesce(json_agg(json_build_object(
      'child_id', g.child_id,
      'relation', g.relation,
      'full_name', p.full_name,
      'phone', p.phone
    ) order by g.child_id, p.full_name), '[]')
    from guardians g join profiles p on p.id = g.profile_id
  ),

  'child_health', (
    select coalesce(json_agg(json_build_object(
      'child_id', h.child_id,
      'medical_history', h.medical_history,
      'allergies', h.allergies,
      'medications', h.medications,
      'referring_md', h.referring_md,
      'assessment_summary', h.assessment_summary
    )), '[]')
    from child_health h
  ),

  'sessions', (
    select coalesce(json_agg(json_build_object(
      'id', s.id,
      'child_id', s.child_id,
      'scheduled_at', s.scheduled_at,
      'status', s.status,
      'activities_done', s.activities_done,
      'therapist_note', s.therapist_note,
      'private_note', n.note,
      'fee_amount', s.fee_amount
    ) order by s.scheduled_at), '[]')
    from sessions s left join session_private_notes n on n.session_id = s.id
  ),

  'payments', (
    select coalesce(json_agg(json_build_object(
      'id', p.id,
      'child_id', p.child_id,
      'amount', p.amount,
      'method', p.method,
      'paid_at', p.paid_at,
      'note', p.note
    ) order by p.paid_at), '[]')
    from payments p
  ),

  -- Aktarımdan sonra bakiyeleri karşılaştırmak için portalın kendi hesabı.
  'balances', (
    select coalesce(json_agg(json_build_object(
      'child_id', b.child_id,
      'total_fee', b.total_fee,
      'total_paid', b.total_paid
    )), '[]')
    from child_balances b
  )
) as portal_export;
