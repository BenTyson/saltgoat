<script lang="ts">
  import { getAccessNotice } from '$lib/data/accessNotices';

  interface Props {
    peakSlug: string;
    class?: string;
  }

  let { peakSlug, class: className = '' }: Props = $props();

  const notice = $derived(getAccessNotice(peakSlug));
</script>

{#if notice}
  <div
    role="note"
    class="rounded-xl border border-semantic-danger/40 bg-red-50 dark:bg-red-950 p-4 text-slate-900 dark:text-white {className}"
  >
    <p class="font-semibold">{notice.title}</p>
    <p class="mt-1 text-sm">{notice.body}</p>
    <p class="mt-2 text-xs text-slate-600 dark:text-slate-300">
      Source:
      <a href={notice.sourceUrl} target="_blank" rel="noopener noreferrer" class="underline">{notice.sourceName}</a>.
      Check for changes before you go.
    </p>
  </div>
{/if}
