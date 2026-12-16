-- Backfill Theo Garden media metadata from the immutable GitHub source index.
-- Storage objects are migrated independently and can be resumed safely.
insert into public.garden_media (
  id, entry_id, storage_path, original_path, mime_type, sort_order
)
values
  ('legacy:notes/2026-03-12/images/072953-1.jpg','2026-03-12:1773271793976','notes/2026-03-12/images/072953-1.jpg','notes/2026-03-12/images/072953-1.jpg','image/jpeg',0),
  ('legacy:notes/2026-03-12/images/072817-1.jpeg','2026-03-12:1773271697530','notes/2026-03-12/images/072817-1.jpeg','notes/2026-03-12/images/072817-1.jpeg','image/jpeg',0),
  ('legacy:notes/2026-03-09/images/214412-1.jpeg','2026-03-09:1773063852842','notes/2026-03-09/images/214412-1.jpeg','notes/2026-03-09/images/214412-1.jpeg','image/jpeg',0),
  ('legacy:notes/2026-03-03/images/083300-1.jpeg','2026-03-03:1772497980649','notes/2026-03-03/images/083300-1.jpeg','notes/2026-03-03/images/083300-1.jpeg','image/jpeg',0),
  ('legacy:notes/2026-02-25/images/131239-1.jpeg','2026-02-25:1771996359485','notes/2026-02-25/images/131239-1.jpeg','notes/2026-02-25/images/131239-1.jpeg','image/jpeg',0),
  ('legacy:notes/2026-02-25/images/131239-2.jpeg','2026-02-25:1771996359485','notes/2026-02-25/images/131239-2.jpeg','notes/2026-02-25/images/131239-2.jpeg','image/jpeg',1),
  ('legacy:notes/2026-02-25/images/131239-3.jpg','2026-02-25:1771996359485','notes/2026-02-25/images/131239-3.jpg','notes/2026-02-25/images/131239-3.jpg','image/jpeg',2),
  ('legacy:notes/2026-02-14/images/183626-1.jpeg','2026-02-14:1771065386319','notes/2026-02-14/images/183626-1.jpeg','notes/2026-02-14/images/183626-1.jpeg','image/jpeg',0),
  ('legacy:notes/2026-02-14/images/182235-1.jpg','2026-02-14:1771064555632','notes/2026-02-14/images/182235-1.jpg','notes/2026-02-14/images/182235-1.jpg','image/jpeg',0),
  ('legacy:notes/2026-02-14/images/182235-2.jpeg','2026-02-14:1771064555632','notes/2026-02-14/images/182235-2.jpeg','notes/2026-02-14/images/182235-2.jpeg','image/jpeg',1),
  ('legacy:notes/2026-02-14/images/182235-3.jpg','2026-02-14:1771064555632','notes/2026-02-14/images/182235-3.jpg','notes/2026-02-14/images/182235-3.jpg','image/jpeg',2),
  ('legacy:notes/2026-02-14/images/182235-4.jpg','2026-02-14:1771064555632','notes/2026-02-14/images/182235-4.jpg','notes/2026-02-14/images/182235-4.jpg','image/jpeg',3),
  ('legacy:notes/2026-02-09/images/134439-1.jpeg','2026-02-09:1770615879312','notes/2026-02-09/images/134439-1.jpeg','notes/2026-02-09/images/134439-1.jpeg','image/jpeg',0),
  ('legacy:notes/2026-02-09/images/134439-2.jpeg','2026-02-09:1770615879312','notes/2026-02-09/images/134439-2.jpeg','notes/2026-02-09/images/134439-2.jpeg','image/jpeg',1),
  ('legacy:notes/2026-02-09/images/134439-3.jpeg','2026-02-09:1770615879312','notes/2026-02-09/images/134439-3.jpeg','notes/2026-02-09/images/134439-3.jpeg','image/jpeg',2),
  ('legacy:notes/2026-02-09/images/134439-4.jpeg','2026-02-09:1770615879312','notes/2026-02-09/images/134439-4.jpeg','notes/2026-02-09/images/134439-4.jpeg','image/jpeg',3),
  ('legacy:notes/2026-02-09/images/092734-1.jpg','2026-02-09:1770600454645','notes/2026-02-09/images/092734-1.jpg','notes/2026-02-09/images/092734-1.jpg','image/jpeg',0),
  ('legacy:notes/2026-02-06/images/095641-1.jpeg','2026-02-06:1770343001268','notes/2026-02-06/images/095641-1.jpeg','notes/2026-02-06/images/095641-1.jpeg','image/jpeg',0),
  ('legacy:notes/2026-02-06/images/093053-1.jpeg','2026-02-06:1770341453323','notes/2026-02-06/images/093053-1.jpeg','notes/2026-02-06/images/093053-1.jpeg','image/jpeg',0)
on conflict (id) do update set
  entry_id = excluded.entry_id,
  storage_path = excluded.storage_path,
  original_path = excluded.original_path,
  mime_type = excluded.mime_type,
  sort_order = excluded.sort_order;
