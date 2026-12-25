export interface AccessNotice {
	title: string;
	body: string;
	sourceName: string;
	sourceUrl: string;
	/** When someone last confirmed this against the source (YYYY-MM-DD). */
	checkedOn: string;
}

/** Legal closures, by peak slug. Shown above everything else on peak and route pages. */
const ACCESS_NOTICES: Record<string, AccessNotice> = {
	'mt-bross': {
		title: 'The summit of Mt. Bross is closed',
		body: 'The top is private land and there is no legal public access to it. The Forest Service bought nearby land in March 2026, but not the summit. Stay on the signed trail that goes around it.',
		sourceName: 'The Next Summit, March 2026',
		sourceUrl:
			'https://thenextsummit.org/usfs-adds-mount-bross-land-to-national-forest-but-the-summit-remains-closed/',
		checkedOn: '2026-12-25'
	}
};

export function getAccessNotice(peakSlug: string): AccessNotice | null {
	return ACCESS_NOTICES[peakSlug] ?? null;
}
