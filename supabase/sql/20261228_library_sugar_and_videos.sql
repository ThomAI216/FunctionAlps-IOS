-- 2026-12-28 · Library: the article on sugar and four appraised videos (owner: "upload through the database"). Applied on CM OS after a rolled-back dry run.
-- How a video is appraised and what was refused: docs/library-evidence-score.md.
do $do$
declare n uuid; ch uuid; c int; tg text;
begin
  select id into ch from public.delivery_channels where slug='patient_app';
  insert into public.kb_nodes (space,path,template,title,slug,kicker,summary,body_md,visibility,status,published_at,editorial_priority,ai_access,language,appearance)
  values ('patient_resources','patient_resources.library_one_day_with_sugar'::ltree,'article','Sugar: what it does, where it hides','one-day-with-sugar','Nutrition',
   'What research says about sugar over a normal day, how sure we are, and where to look first.',$fa$Sugar has a bad name, and a talent for hiding. This is not a call to give it up. It is a look at what research says about it over a normal day, how sure we are, and where to look first.

## Where it hides

Most of us think of sweets and desserts. But a large American study of packaged foods people bought found sweeteners in 75% of them, and in nearly all ready-to-eat cereals and energy bars. That study is from 2012, and Swiss shelves may differ. The habit it suggests is still a good one: turn the packet round and read the ingredients.

On a label, sugar goes by several names: sugar, syrup, glucose, fructose, dextrose, juice concentrate.

## Where it comes from seems to matter

A review of controlled trials in the BMJ compared foods that contain fructose. When they took the place of other foods with the same energy, most of them, whole fruit above all, did no harm to blood sugar control. Sugary drinks and juice, added on top of what people already ate, did. The authors call the certainty low, so we take it as a direction, not a law.

In practice: whole fruit is not the problem. Sweet drinks are the first place to look.

## The sugar rush that did not show up

Many of us reach for something sweet when we are tired. When researchers put 31 studies together, sugar and other carbohydrates did not lift mood at any moment. In the first hour, people tended to feel more tired and less alert.

So if a biscuit at three o'clock never quite does the job, that fits what was measured.

## A walk after the meal

Small, short trials suggest that walking soon after a meal softens the rise in blood sugar more than walking before it or much later. You can read more in **The 5-minute walk after eating**.

## What we do not know

A large review of reviews in the BMJ concludes that eating a lot of sugar is generally more harmful than helpful for health. But much of that research follows people over time without proving the cause, and its quality is mixed. The walking trials are small and short.

## What to do

- Look at your drinks first.
- Read the label of one food you often buy.
- When you want something sweet, start with fruit.

If you have diabetes, take medicine for your blood sugar, or have a difficult relationship with food, talk to your care team before you change what you eat.

**Know where it is, then choose.**

## References

1. Ng SW, et al. Use of caloric and noncaloric sweeteners in US consumer packaged foods, 2005-2009. *J Acad Nutr Diet.* 2012. PMID: 23102182. [doi:10.1016/j.jand.2012.07.009](https://doi.org/10.1016/j.jand.2012.07.009)
2. Choo VL, et al. Food sources of fructose-containing sugars and glycaemic control: systematic review and meta-analysis of controlled intervention studies. *BMJ.* 2018 (corrected 2019). PMID: 30463844. [doi:10.1136/bmj.k4644](https://doi.org/10.1136/bmj.k4644)
3. Mantantzis K, et al. Sugar rush or sugar crash? A meta-analysis of carbohydrate effects on mood. *Neurosci Biobehav Rev.* 2019. PMID: 30951762. [doi:10.1016/j.neubiorev.2019.03.016](https://doi.org/10.1016/j.neubiorev.2019.03.016)
4. Engeroff T, et al. After Dinner Rest a While, After Supper Walk a Mile? A systematic review with meta-analysis. *Sports Med.* 2023. PMID: 36715875. [doi:10.1007/s40279-022-01808-7](https://doi.org/10.1007/s40279-022-01808-7)
5. Huang Y, et al. Dietary sugar consumption and health: umbrella review. *BMJ.* 2023. PMID: 37019448. [doi:10.1136/bmj-2022-071609](https://doi.org/10.1136/bmj-2022-071609)$fa$,array['public_free']::public.library_visibility[],'published',now(),'recommended','internal_only','en','{"cover_url":null}') returning id into n;
  insert into public.kb_node_channels (node_id,channel_id,enabled) values (n,ch,true);
  foreach tg in array array['format/article','member/minutes:4','pillar/nutrition'] loop
    insert into public.kb_tags (kind,slug,label) values (split_part(tg,'/',1),split_part(tg,'/',2),split_part(tg,'/',2)) on conflict (kind,slug) do nothing;
    insert into public.kb_node_tags (node_id,tag_id) select n,id from public.kb_tags where kind=split_part(tg,'/',1) and slug=split_part(tg,'/',2);
  end loop;
  select count(*) into c from public.content_list(p_channel_slug=>'website',p_allowed_tiers=>array['public_free']::public.library_visibility[],p_limit=>500) x where x.slug='one-day-with-sugar';
  if c<>0 then raise exception 'would reach the website'; end if;
  select count(*) into c from public.content_list(p_channel_slug=>'patient_app',p_allowed_tiers=>array['public_free']::public.library_visibility[],p_limit=>500) x where x.slug='one-day-with-sugar';
  if c<>1 then raise exception 'not in the app library: %',c; end if;
  update public.habit_bank set resources=$fa$[{"url": "https://www.youtube.com/watch?v=1sISguPDlhY", "kind": "video", "title": "How the food you eat affects your gut", "source": "youtube"}]$fa$::jsonb||coalesce(resources,'[]'::jsonb) where id='3064838c-7bac-47b8-a47d-3b6adbd01ec8' and not coalesce(resources,'[]'::jsonb)::text like '%1sISguPDlhY%'; get diagnostics c=row_count; if c<>1 then raise exception 'card 3064838c-7bac-47b8-a47d-3b6adbd01ec8: %',c; end if;
  update public.habit_bank set resources=$fa$[{"url": "https://www.youtube.com/watch?v=Y8ZXOfWUbms", "kind": "video", "title": "How does your body know what time it is?", "source": "youtube"}]$fa$::jsonb||coalesce(resources,'[]'::jsonb) where id='afa499c9-5033-43d3-bf0c-81f2b8e70819' and not coalesce(resources,'[]'::jsonb)::text like '%Y8ZXOfWUbms%'; get diagnostics c=row_count; if c<>1 then raise exception 'card afa499c9-5033-43d3-bf0c-81f2b8e70819: %',c; end if;
  update public.habit_bank set resources=$fa$[{"url": "https://www.youtube.com/watch?v=8KkKuTCFvzI", "kind": "video", "title": "What makes a good life?", "source": "youtube"}]$fa$::jsonb||coalesce(resources,'[]'::jsonb) where id='21bdbd09-0448-4d1d-b9e3-9c8652fb0fb0' and not coalesce(resources,'[]'::jsonb)::text like '%8KkKuTCFvzI%'; get diagnostics c=row_count; if c<>1 then raise exception 'card 21bdbd09-0448-4d1d-b9e3-9c8652fb0fb0: %',c; end if;
  update public.habit_bank set resources=$fa$[{"url": "https://www.youtube.com/watch?v=j4LSwZ05laQ", "kind": "video", "title": "Want to be more creative? Go for a walk", "source": "youtube"}]$fa$::jsonb||coalesce(resources,'[]'::jsonb) where id='e1fa2054-b801-44a9-a329-6e3c25ea6e98' and not coalesce(resources,'[]'::jsonb)::text like '%j4LSwZ05laQ%'; get diagnostics c=row_count; if c<>1 then raise exception 'card e1fa2054-b801-44a9-a329-6e3c25ea6e98: %',c; end if;
end $do$;