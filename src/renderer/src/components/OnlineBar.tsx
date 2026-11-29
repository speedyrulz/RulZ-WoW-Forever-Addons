import { CloudDownload, Loader2 } from 'lucide-react'
import { Button } from './ui'

export function OnlineBar({ checking, disabled, onCheck }: { checking: boolean; disabled: boolean; onCheck: () => void }) {
  return (
    <section className="flex flex-wrap items-center justify-between gap-3 rounded-xl border border-border bg-panel px-4 py-3">
      <p className="text-[13.5px] text-muted">
        This installer has the addon versions from when it was built. Check GitHub for newer ones.
      </p>
      <Button onClick={onCheck} disabled={disabled || checking}>
        {checking ? <Loader2 className="size-4 animate-spin" /> : <CloudDownload className="size-4" />}
        Check for updates
      </Button>
    </section>
  )
}
