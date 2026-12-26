-- Correct peak and route facts that contradict each other. Checked 2026-12-26.
-- Each change names its source. Rows edited since then are left alone where the
-- old value is known.

-- 1) Rank follows elevation. Elevations were updated in 2024 but some ranks
--    were not. Peaks with the same elevation share a rank.
UPDATE public.peaks p
SET rank = ranked.new_rank
FROM (SELECT id, rank() OVER (ORDER BY elevation DESC) AS new_rank FROM public.peaks) ranked
WHERE p.id = ranked.id AND p.rank IS DISTINCT FROM ranked.new_rank;

-- 2) Prominence, where it was more than 3% off.
--    Source: https://en.wikipedia.org/wiki/List_of_Colorado_fourteeners
UPDATE public.peaks p
SET prominence_ft = fix.new_ft
FROM (VALUES
    ('la-plata-peak', 1996, 1836),
    ('uncompahgre-peak', 2929, 4277),
    ('mt-lincoln', 926, 3862),
    ('quandary-peak', 1978, 1125),
    ('grays-peak', 3054, 2770),
    ('mt-antero', 2029, 2503),
    ('torreys-peak', 447, 560),
    ('mt-wilson', 1526, 4024),
    ('mt-shavano', 2149, 1619),
    ('mt-princeton', 2037, 2177),
    ('mt-belford', 2037, 1337),
    ('crestone-needle', 317, 457),
    ('mt-yale', 1976, 1896),
    ('mt-bross', 292, 312),
    ('kit-carson-peak', 825, 1025),
    ('maroon-peak', 1196, 2336),
    ('tabeguache-peak', 475, 455),
    ('mt-oxford', 633, 653),
    ('mt-sneffels', 2313, 3050),
    ('mt-democrat', 1227, 768),
    ('capitol-peak', 1978, 1750),
    ('snowmass-mountain', 2272, 1152),
    ('mt-eolus', 1543, 1024),
    ('windom-peak', 822, 2187),
    ('missouri-mountain', 927, 847),
    ('mt-bierstadt', 1693, 720),
    ('humboldt-peak', 1244, 1204),
    ('sunlight-peak', 539, 399),
    ('handies-peak', 2437, 1908),
    ('culebra-peak', 1877, 4827),
    ('mt-lindsey', 1622, 1542),
    ('mt-sherman', 1276, 850),
    ('redcloud-peak', 1674, 1436),
    ('pyramid-peak', 1298, 1638),
    ('san-luis-peak', 2194, 3113),
    ('wilson-peak', 737, 857),
    ('wetterhorn-peak', 1535, 1635),
    ('mt-of-the-holy-cross', 2245, 2113),
    ('huron-peak', 2023, 1423),
    ('sunshine-peak', 601, 501)
) AS fix(slug, old_ft, new_ft)
WHERE p.slug = fix.slug AND p.prominence_ft = fix.old_ft;

-- 3) Pikes Peak, Northwest Slopes. The distance, gain and parking are for the
--    Crags route, but the trailhead and text were for the Barr Trail.
--    Sources: https://5280.com/2017/06/hike-like-pikes-peaks-northwest-slopes/ (14 miles, 4,300 ft)
--    and the Forest Service pages crags-trailhead-664 (position, access) and
--    devils-playground-trailhead-753 (route). Elevation is the ground elevation there.
UPDATE public.routes r
SET trailhead_name = 'Crags Trailhead',
    trailhead_elevation = 10100,
    trailhead_latitude = 38.87139,
    trailhead_longitude = -105.11988,
    description = 'The quieter west side route up America''s Mountain. The first half mile follows the Crags Trail. At the fork, bear right, cross the creek and follow the Devil''s Playground Trail to timberline, where it meets the Pikes Peak Highway. Follow the cairns from there to the summit.',
    gear_notes = 'A long day at high altitude, so start early and acclimate first. Expect wind and summer lightning on the long stretch above timberline.'
FROM public.peaks p
WHERE r.peak_id = p.id AND p.slug = 'pikes-peak' AND r.slug = 'northwest-slopes'
  AND r.trailhead_name = 'Barr Trail Trailhead';

-- 4) Columbia, West Slopes starts at North Cottonwood, not Frenchman Creek,
--    which is on the east side.
--    Sources: Forest Service page mount-columbia-fourteener (trailhead, route),
--    USGS North Cottonwood trailhead (position). Same elevation as Harvard's route.
UPDATE public.routes r
SET trailhead_name = 'North Cottonwood Trailhead',
    trailhead_elevation = 9900,
    trailhead_latitude = 38.87082,
    trailhead_longitude = -106.26602,
    description = replace(r.description, 'scenic Frenchman Creek drainage', 'Horn Fork Basin')
FROM public.peaks p
WHERE r.peak_id = p.id AND p.slug = 'mt-columbia' AND r.slug = 'west-slopes'
  AND r.trailhead_name = 'Frenchman Creek Trailhead';

-- Harvard uses the same trailhead. Its old position was 387 ft above the listed elevation.
UPDATE public.routes r
SET trailhead_latitude = 38.87082, trailhead_longitude = -106.26602
FROM public.peaks p
WHERE r.peak_id = p.id AND p.slug = 'mt-harvard' AND r.slug = 'south-slopes'
  AND abs(r.trailhead_latitude - 38.8664) < 0.00001 AND abs(r.trailhead_longitude + 106.2622) < 0.00001;

-- 5) Kit Carson starts at Willow Lake, but its parking was copied from South
--    Colony Lakes. Source: our Challenger Point route, same trailhead.
UPDATE public.routes r
SET parking_type = c.parking_type, parking_fee_notes = c.parking_fee_notes, parking_notes = c.parking_notes
FROM public.peaks p, public.routes c JOIN public.peaks cp ON cp.id = c.peak_id
WHERE r.peak_id = p.id AND p.slug = 'kit-carson-peak' AND r.slug = 'via-challenger'
  AND cp.slug = 'challenger-point' AND c.slug = 'north-slopes'
  AND r.parking_notes LIKE '%South Colony Lakes%';

-- 6) Democrat had no parking details. Source: our Lincoln route, same trailhead.
UPDATE public.routes r
SET parking_type = l.parking_type, parking_capacity = l.parking_capacity,
    parking_fee_type = l.parking_fee_type, parking_fee_amount = l.parking_fee_amount,
    parking_notes = l.parking_notes, restroom_available = l.restroom_available, cell_service = l.cell_service
FROM public.peaks p, public.routes l JOIN public.peaks lp ON lp.id = l.peak_id
WHERE r.peak_id = p.id AND p.slug = 'mt-democrat' AND r.slug = 'east-slopes'
  AND lp.slug = 'mt-lincoln' AND l.slug = 'west-ridge'
  AND r.parking_type IS NULL AND r.parking_notes IS NULL;

-- 7) Quandary, East Ridge needs a reservation or the shuttle in summer.
--    Sources: Forest Service page quandary-peak-th-47,
--    https://gobreck.com/go-breck/quandary-peak-hiking-guide/. Prices change, so none is stored.
UPDATE public.routes r
SET parking_type = 'paid_lot', parking_fee_type = 'paid_daily', shuttle_available = true,
    parking_notes = 'In summer you need a parking reservation or the shuttle from Breckenridge. Book at hikequandary.com. No parking on McCullough Gulch Road, Blue Lakes Road or Highway 9.'
FROM public.peaks p
WHERE r.peak_id = p.id AND p.slug = 'quandary-peak' AND r.slug = 'east-ridge';

-- 8) Text that contradicted the route's own name or fields.
-- El Diente. Sources: Forest Service Kilpacker Basin Trail #157, 14ers.com trailhead page (2WD road).
UPDATE public.routes r
SET description = replace(r.description, 'via the north slopes', 'through Kilpacker Basin and up the south slopes'),
    gear_notes = replace(r.gear_notes, '4WD required. ', ''),
    four_wd_required = false
FROM public.peaks p
WHERE r.peak_id = p.id AND p.slug = 'el-diente-peak' AND r.slug = 'south-slopes';

-- Castle. Sources: https://www.14ers.org/?p=556 (Ashcroft, Montezuma Basin),
-- SummitPost "Northeast Ridge Route (standard)".
UPDATE public.routes r
SET description = 'The standard route starts beyond the ghost town of Ashcroft and climbs the rough road into Montezuma Basin. The northeast ridge offers Class 2 scrambling to the summit. The Castle-Conundrum traverse is a popular extension.'
FROM public.peaks p
WHERE r.peak_id = p.id AND p.slug = 'castle-peak' AND r.slug = 'northeast-ridge'
  AND r.description LIKE '%northwest ridge%';

-- Crestone Needle. Source: https://summitpost.org/standard-route-south-face/320712 (Class 3 or 4).
UPDATE public.routes r
SET description = replace(r.description, 'Solid Class 3 climbing', 'Class 3 and 4 climbing')
FROM public.peaks p
WHERE r.peak_id = p.id AND p.slug = 'crestone-needle' AND r.slug = 'south-face';

-- Elbert, East Ridge. The listed trailhead is the upper one, at the end of a 4WD
-- road. Source: 14ers.com South Elbert trailhead page.
UPDATE public.routes r
SET four_wd_required = true
FROM public.peaks p
WHERE r.peak_id = p.id AND p.slug = 'mt-elbert' AND r.slug = 'east-ridge';
