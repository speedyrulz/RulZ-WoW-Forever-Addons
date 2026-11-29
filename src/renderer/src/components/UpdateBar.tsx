import { ArrowUpCircle, Loader2 } from 'lucide-react'
import { Button } from './ui'

export function UpdateBar({
  count,
  busy,
  disabled,
  onUpdateAll
}: {
  count: number
  busy: boolean
  disabled: boolean
  onUpdateAll: () => void
}) {
  return (
    <section className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-accent/40 bg-accent-soft px-4 py-3">
      <p className="flex items-center gap-2 text-[13.5px] text-accent-text">
        <ArrowUpCircle className="size-4" />
        {count === 1 ? '1 addon has an update.' : `${count} addons have updates.`}
      </p>
      <Button variant="primary" onClick={onUpdateAll} disabled={disabled || busy}>
        {busy ? <Loader2 className="size-4 animate-spin" /> : <ArrowUpCircle className="size-4" />}
        Update all
      </Button>
    </section>
  )
}
