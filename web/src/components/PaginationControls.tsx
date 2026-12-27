import { type FormEvent, useEffect, useState } from "react";

import { Button } from "@/components/ui/button";
import { Input } from "@/components/ui/input";
import {
  Pagination,
  PaginationContent,
  PaginationEllipsis,
  PaginationFirst,
  PaginationItem,
  PaginationLast,
  PaginationLink,
  PaginationNext,
  PaginationPrevious,
} from "@/components/ui/pagination";
import { cn } from "@/lib/utils";

export function getVisiblePages(
  currentPage: number,
  totalPages: number,
  siblingCount = 1,
): Array<number | "ellipsis"> {
  const safeTotal = Math.max(1, totalPages);
  if (safeTotal === 1) return [1];

  const safeCurrent = Math.min(Math.max(1, currentPage), safeTotal);
  const start = Math.max(2, safeCurrent - siblingCount);
  const end = Math.min(safeTotal - 1, safeCurrent + siblingCount);

  const pages: Array<number | "ellipsis"> = [1];
  if (start > 2) {
    pages.push("ellipsis");
  }
  for (let p = start; p <= end; p += 1) {
    pages.push(p);
  }
  if (end < safeTotal - 1) {
    pages.push("ellipsis");
  }
  pages.push(safeTotal);
  return pages;
}

export function parseJumpPage(raw: string, totalPages: number): number | null {
  const trimmed = raw.trim();
  if (!/^\d+$/.test(trimmed)) return null;
  const parsed = Number.parseInt(trimmed, 10);
  if (Number.isNaN(parsed) || parsed < 1) return null;
  return Math.min(parsed, Math.max(1, totalPages));
}

export interface PaginationControlsProps {
  currentPage: number;
  totalPages: number;
  totalItems?: number;
  pageSize?: number;
  onPageChange: (page: number) => void;
  disabled?: boolean;
  compact?: boolean;
  className?: string;
}

export function PaginationControls({
  currentPage,
  totalPages,
  totalItems,
  pageSize,
  onPageChange,
  disabled = false,
  compact = false,
  className,
}: PaginationControlsProps) {
  const safeTotal = Math.max(1, totalPages);
  const safeCurrent = Math.min(Math.max(1, currentPage), safeTotal);
  const [jumpInput, setJumpInput] = useState(String(safeCurrent));

  useEffect(() => {
    setJumpInput(String(safeCurrent));
  }, [safeCurrent]);

  const visiblePages = getVisiblePages(safeCurrent, safeTotal, compact ? 0 : 1);
  const hasRange = totalItems !== undefined && pageSize !== undefined && totalItems > 0;
  const rangeStart = hasRange ? (safeCurrent - 1) * pageSize + 1 : 0;
  const rangeEnd = hasRange ? Math.min(safeCurrent * pageSize, totalItems) : 0;

  function handleJumpSubmit(e: FormEvent) {
    e.preventDefault();
    if (disabled || safeTotal <= 1) return;
    const target = parseJumpPage(jumpInput, safeTotal);
    if (target === null) {
      setJumpInput(String(safeCurrent));
      return;
    }
    setJumpInput(String(target));
    if (target !== safeCurrent) {
      onPageChange(target);
    }
  }

  return (
    <div className={cn("space-y-2", className)}>
      <Pagination className={cn(!compact && "mx-0 w-auto")}>
        <PaginationContent className="flex-wrap justify-center gap-0.5 sm:gap-1">
          <PaginationItem>
            <PaginationFirst
              disabled={disabled || safeCurrent <= 1}
              onClick={() => onPageChange(1)}
              className={cn(compact && "h-7 px-1.5 text-[11px]")}
            />
          </PaginationItem>
          <PaginationItem>
            <PaginationPrevious
              disabled={disabled || safeCurrent <= 1}
              onClick={() => onPageChange(safeCurrent - 1)}
              className={cn(compact && "h-7 px-1.5 text-[11px]")}
            />
          </PaginationItem>

          {visiblePages.map((entry, idx) =>
            entry === "ellipsis" ? (
              <PaginationItem key={`ellipsis-${idx}`}>
                <PaginationEllipsis className={cn(compact && "h-7 w-5")} />
              </PaginationItem>
            ) : (
              <PaginationItem key={entry}>
                <PaginationLink
                  isActive={entry === safeCurrent}
                  disabled={disabled}
                  onClick={() => onPageChange(entry)}
                  className={cn(compact && "h-7 min-w-7 px-1.5 tabular-nums")}
                >
                  {entry}
                </PaginationLink>
              </PaginationItem>
            ),
          )}

          <PaginationItem>
            <PaginationNext
              disabled={disabled || safeCurrent >= safeTotal}
              onClick={() => onPageChange(safeCurrent + 1)}
              className={cn(compact && "h-7 px-1.5 text-[11px]")}
            />
          </PaginationItem>
          <PaginationItem>
            <PaginationLast
              disabled={disabled || safeCurrent >= safeTotal}
              onClick={() => onPageChange(safeTotal)}
              className={cn(compact && "h-7 px-1.5 text-[11px]")}
            />
          </PaginationItem>
        </PaginationContent>
      </Pagination>

      <div
        className={cn(
          "flex flex-wrap items-center justify-between gap-2 text-[11px] text-muted-foreground",
          compact && "px-1",
        )}
      >
        <span className="tabular-nums">
          {hasRange
            ? compact
              ? `Page ${safeCurrent} of ${safeTotal} (${totalItems})`
              : `Showing ${rangeStart}–${rangeEnd} of ${totalItems} · Page ${safeCurrent}/${safeTotal}`
            : `Page ${safeCurrent} of ${safeTotal}`}
        </span>
        <form onSubmit={handleJumpSubmit} className="flex items-center gap-1.5">
          <span className="text-[11px]">Page</span>
          <Input
            type="number"
            min={1}
            max={safeTotal}
            inputMode="numeric"
            value={jumpInput}
            onChange={(e) => setJumpInput(e.target.value)}
            disabled={disabled || safeTotal <= 1}
            aria-label="Jump to page"
            className="h-7 w-14 px-1.5 text-center text-xs tabular-nums"
          />
          <Button
            type="submit"
            variant="outline"
            size="sm"
            disabled={disabled || safeTotal <= 1}
            className="h-7 px-2 text-xs"
          >
            Go
          </Button>
        </form>
      </div>
    </div>
  );
}
