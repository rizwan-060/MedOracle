import type { ReactNode } from "react";
import { ChevronLeft, ChevronRight } from "lucide-react";
import { Button } from "@/components/ui/button";
import { Card } from "@/components/ui/card";
import { Table, TBody, TD, TH, THead, TR } from "@/components/ui/table";
import { EmptyState, ErrorPanel, TableSkeleton } from "@/components/shared/QueryState";
import { cn } from "@/lib/utils";

export interface Column<T> { header: string; cell: (row: T) => ReactNode; className?: string }

export function DataTable<T>({ columns, rows, rowKey, onRowClick, loading, error, onRetry, emptyTitle, emptyDescription, onReset, page }: {
  columns: Column<T>[]; rows: T[] | undefined; rowKey: (row: T) => string; onRowClick?: (row: T) => void;
  loading?: boolean; error?: unknown; onRetry?: () => void; emptyTitle?: string; emptyDescription?: string; onReset?: () => void;
  page?: { offset: number; limit: number; total: number; onChange: (offset: number) => void };
}) {
  return (
    <Card className="overflow-hidden">
      {error ? <div className="p-4"><ErrorPanel error={error} onRetry={onRetry} /></div>
        : loading ? <TableSkeleton />
        : !rows?.length ? <EmptyState title={emptyTitle} description={emptyDescription ?? "No records match the current filters."} action={onReset && <Button size="sm" variant="outline" onClick={onReset}>Reset filters</Button>} />
        : (
          <Table>
            <THead><TR className="hover:bg-transparent">{columns.map((c) => <TH key={c.header} className={c.className}>{c.header}</TH>)}</TR></THead>
            <TBody>
              {rows.map((r) => (
                <TR key={rowKey(r)} onClick={onRowClick ? () => onRowClick(r) : undefined} className={cn(onRowClick && "cursor-pointer")}
                  tabIndex={onRowClick ? 0 : undefined} onKeyDown={onRowClick ? (e) => { if (e.key === "Enter") onRowClick(r); } : undefined}>
                  {columns.map((c) => <TD key={c.header} className={c.className}>{c.cell(r)}</TD>)}
                </TR>
              ))}
            </TBody>
          </Table>
        )}
      {page && !error && !loading && page.total > 0 && (
        <div className="flex items-center justify-between border-t px-4 py-2 text-xs text-muted-foreground">
          <span className="num">{page.offset + 1}–{Math.min(page.offset + page.limit, page.total)} of {page.total}</span>
          <div className="flex gap-1">
            <Button size="icon" variant="ghost" aria-label="Previous page" disabled={page.offset === 0} onClick={() => page.onChange(Math.max(0, page.offset - page.limit))}><ChevronLeft /></Button>
            <Button size="icon" variant="ghost" aria-label="Next page" disabled={page.offset + page.limit >= page.total} onClick={() => page.onChange(page.offset + page.limit)}><ChevronRight /></Button>
          </div>
        </div>
      )}
    </Card>
  );
}
