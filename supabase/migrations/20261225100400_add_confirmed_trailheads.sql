-- Put back trailhead positions for 30 of the 43 routes cleared in
-- 20261225100300_remove_wrong_facts.sql. Each one comes from public domain
-- Forest Service or USGS data (looked up 2026-12-25), is within 100 ft of the
-- route's listed trailhead elevation, and agrees with a second source.
-- Fills empty positions only, so a pin entered since then stays as it is.
UPDATE public.routes r
SET trailhead_latitude = good.lat, trailhead_longitude = good.lng
FROM public.peaks p, (VALUES
    ('quandary-peak', 'east-ridge', 39.38495, -106.06200), -- Forest Service, Quandary Peak Trailhead #47
    ('mt-yale', 'southwest-slopes', 38.81494, -106.33425), -- Forest Service, Denny Creek Trailhead
    ('capitol-peak', 'knife-edge', 39.23415, -107.08000), -- Forest Service, Capitol Creek Trailhead #1961
    ('snowmass-mountain', 'east-slopes', 39.20008, -106.99408), -- Forest Service, start of Maroon Snowmass Trail #1975
    ('pyramid-peak', 'northeast-ridge', 39.09860, -106.93833), -- USGS, Maroon Bells Overnight trailhead
    ('mt-of-the-holy-cross', 'north-ridge', 39.50028, -106.43333), -- Forest Service, Mount of the Holy Cross Trailhead #2009
    ('grays-peak', 'north-slopes', 39.66105, -105.78400), -- Forest Service, Grays Peak Trailhead
    ('torreys-peak', 'south-slopes', 39.66105, -105.78400), -- Forest Service, Grays Peak Trailhead
    ('torreys-peak', 'grays-torreys-combo', 39.66105, -105.78400), -- Forest Service, Grays Peak Trailhead
    ('san-luis-peak', 'northeast-ridge', 38.02471, -106.84083), -- Forest Service, Stewart Creek Trailhead #470
    ('la-plata-peak', 'northwest-ridge', 39.06790, -106.50491), -- Forest Service, La Plata Peak; USGS, La Plata North
    ('tabeguache-peak', 'via-shavano', 38.59670, -106.19658), -- Forest Service, Mount Shavano and Tabeguache Peak
    ('missouri-mountain', 'northwest-ridge', 38.99796, -106.37502), -- Forest Service, start of Missouri Gulch Trail #1469
    ('mt-belford', 'northwest-ridge', 38.99796, -106.37502), -- Forest Service, start of Missouri Gulch Trail #1469
    ('mt-oxford', 'via-belford', 38.99796, -106.37502), -- Forest Service, start of Missouri Gulch Trail #1469
    ('mt-elbert', 'east-ridge', 39.10382, -106.39438), -- USGS, South Elbert trailhead
    ('huron-peak', 'northwest-slopes', 38.95980, -106.46067), -- Forest Service, start of North Huron Trail #1452
    ('mt-bross', 'east-slopes', 39.32867, -106.12871), -- Forest Service, Kite Lake Campground (same parking area)
    ('mt-cameron', 'via-lincoln', 39.32867, -106.12871), -- Forest Service, Kite Lake Campground (same parking area)
    ('pikes-peak', 'northwest-slopes', 38.85579, -104.93390), -- Forest Service, start of Barr Trail #620
    ('challenger-point', 'north-slopes', 37.98895, -105.66262), -- USGS, Willow Lake trailhead
    ('kit-carson-peak', 'via-challenger', 37.98895, -105.66262), -- USGS, Willow Lake trailhead
    ('el-diente-peak', 'south-slopes', 37.79688, -108.03872), -- Forest Service, start of Kilpacker Trail #203
    ('mt-wilson', 'north-slopes', 37.80510, -108.06325), -- Forest Service, start of Navajo Lake Trail #635
    ('wilson-peak', 'southwest-ridge', 37.88369, -108.01822), -- USGS, Rock of Ages trailhead
    ('uncompahgre-peak', 'south-ridge', 38.06158, -107.42141), -- USGS, Nellie Creek trailhead
    ('redcloud-peak', 'northeast-ridge', 37.93700, -107.46074), -- USGS, Silver Creek Trailhead
    ('sunshine-peak', 'via-redcloud', 37.93700, -107.46074), -- USGS, Silver Creek Trailhead
    ('sunlight-peak', 'south-slopes', 37.63351, -107.69283), -- Forest Service, start of Needle/Johnson Creek Trail #504
    ('windom-peak', 'west-ridge', 37.63351, -107.69283) -- Forest Service, start of Needle/Johnson Creek Trail #504
) AS good(peak_slug, route_slug, lat, lng)
WHERE r.peak_id = p.id
  AND p.slug = good.peak_slug
  AND r.slug = good.route_slug
  AND r.trailhead_latitude IS NULL
  AND r.trailhead_longitude IS NULL;
