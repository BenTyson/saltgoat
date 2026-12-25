-- Remove facts from the site that are wrong. Pages already handle the gaps.

-- 1) Trailhead pins. 43 of 66 routes had a pin whose ground elevation is 500 ft
--    or more away from the elevation listed for that trailhead (terrain tiles,
--    checked 2026-12-25). Fifteen sat on top of a fourteener, so "Open in Maps"
--    sent people to a summit. Clearing them hides the directions link until a
--    checked position is entered. Matching on the old position leaves alone any
--    pin that has been corrected since.
UPDATE public.routes r
SET trailhead_latitude = NULL, trailhead_longitude = NULL
FROM public.peaks p, (VALUES
    ('mt-elbert', 'east-ridge', 39.09933, -106.36714),
    ('blanca-peak', 'northwest-face', 37.5614, -105.5369),
    ('la-plata-peak', 'northwest-ridge', 39.0269, -106.5136),
    ('uncompahgre-peak', 'south-ridge', 38.05, -107.45),
    ('crestone-peak', 'south-face', 37.9403, -105.5381),
    ('grays-peak', 'north-slopes', 39.6358, -105.7869),
    ('torreys-peak', 'south-slopes', 39.63382, -105.81752),
    ('torreys-peak', 'grays-torreys-combo', 39.63382, -105.81752),
    ('quandary-peak', 'west-ridge', 39.40108, -106.0793),
    ('quandary-peak', 'east-ridge', 39.3853, -106.1064),
    ('mt-antero', 'west-slopes', 38.6783, -106.2794),
    ('mt-wilson', 'north-slopes', 37.8417, -107.9333),
    ('mt-cameron', 'via-lincoln', 39.351391, -106.111404),
    ('mt-princeton', 'east-slopes', 38.7447, -106.1928),
    ('mt-belford', 'northwest-ridge', 38.9856, -106.3606),
    ('mt-yale', 'southwest-slopes', 38.8175, -106.3133),
    ('crestone-needle', 'south-face', 37.966972, -105.585304),
    ('mt-bross', 'east-slopes', 39.351391, -106.111404),
    ('el-diente-peak', 'south-slopes', 37.8525, -108.0269),
    ('kit-carson-peak', 'via-challenger', 37.9858, -105.5506),
    ('tabeguache-peak', 'via-shavano', 38.619083, -106.239296),
    ('mt-oxford', 'via-belford', 38.960575, -106.360832),
    ('mt-sneffels', 'south-slopes', 37.994874, -107.784831),
    ('capitol-peak', 'knife-edge', 39.15083, -107.04389),
    ('pikes-peak', 'northwest-slopes', 38.840278, -104.936944),
    ('snowmass-mountain', 'east-slopes', 39.1431, -107.0003),
    ('windom-peak', 'west-ridge', 37.621948, -107.622498),
    ('challenger-point', 'north-slopes', 37.9858, -105.5506),
    ('mt-columbia', 'west-slopes', 38.9028, -106.3458),
    ('missouri-mountain', 'northwest-ridge', 38.960575, -106.360832),
    ('humboldt-peak', 'west-ridge', 37.966972, -105.585304),
    ('sunlight-peak', 'south-slopes', 37.621948, -107.622498),
    ('ellingwood-point', 'south-face', 37.577473, -105.485443),
    ('culebra-peak', 'northwest-ridge', 37.1367, -105.1889),
    ('little-bear-peak', 'hourglass', 37.577473, -105.485443),
    ('redcloud-peak', 'northeast-ridge', 37.9333, -107.3833),
    ('pyramid-peak', 'northeast-ridge', 39.070713, -106.989113),
    ('wilson-peak', 'southwest-ridge', 37.8683, -107.9872),
    ('san-luis-peak', 'northeast-ridge', 37.9308, -106.9083),
    ('wetterhorn-peak', 'southeast-ridge', 38.0658, -107.4906),
    ('mt-of-the-holy-cross', 'north-ridge', 39.4447, -106.4289),
    ('sunshine-peak', 'via-redcloud', 37.94088, -107.421654),
    ('huron-peak', 'northwest-slopes', 38.9539, -106.4025)
) AS bad(peak_slug, route_slug, lat, lng)
WHERE r.peak_id = p.id
  AND p.slug = bad.peak_slug
  AND r.slug = bad.route_slug
  AND abs(r.trailhead_latitude - bad.lat) < 0.00001
  AND abs(r.trailhead_longitude - bad.lng) < 0.00001;

-- 2) Quandary's East Ridge trail line came from the made-up test file
--    data/gpx/quandary-peak-east-ridge.gpx.
UPDATE public.routes r
SET trail_geometry = NULL
FROM public.peaks p
WHERE r.peak_id = p.id
  AND p.slug = 'quandary-peak'
  AND r.slug = 'east-ridge'
  AND (r.trail_geometry->'coordinates'->0->>0)::numeric = -106.1178
  AND (r.trail_geometry->'coordinates'->0->>1)::numeric = 39.3917;

-- 3) Castle Peak's photo shows sandstone towers, not Castle Peak. Pages fall
--    back to a plain mountain drawing until there is a real photo.
UPDATE public.peaks
SET hero_image_url = NULL, thumbnail_url = NULL
WHERE slug = 'castle-peak' AND hero_image_url LIKE '/images/peaks/Castle\_Peak.%';
