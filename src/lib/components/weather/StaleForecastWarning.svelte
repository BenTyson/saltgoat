<script lang="ts">
  import { staleForecastWarning } from '$lib/utils/weather';

  interface Props {
    fetchedAt: string;
    class?: string;
  }

  let { fetchedAt, class: className = '' }: Props = $props();

  const warning = $derived(staleForecastWarning(fetchedAt));
</script>

{#if warning}
  <p
    role="note"
    class="rounded-lg border border-semantic-warning/50 bg-amber-50 dark:bg-amber-950 px-4 py-3 text-sm font-medium text-slate-900 dark:text-white {className}"
  >
    {warning}
  </p>
{/if}
