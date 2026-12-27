import { ChevronLeft, ChevronRight, ChevronsLeft, ChevronsRight, MoreHorizontal } from "lucide-react";
import * as React from "react";

import { buttonVariants } from "@/components/ui/button";
import { cn } from "@/lib/utils";

const Pagination = ({ className, ...props }: React.ComponentProps<"nav">) => (
  <nav
    role="navigation"
    aria-label="pagination"
    className={cn("mx-auto flex w-full justify-center", className)}
    {...props}
  />
);
Pagination.displayName = "Pagination";

const PaginationContent = React.forwardRef<HTMLUListElement, React.ComponentProps<"ul">>(
  ({ className, ...props }, ref) => (
    <ul ref={ref} className={cn("flex flex-row items-center gap-1", className)} {...props} />
  ),
);
PaginationContent.displayName = "PaginationContent";

const PaginationItem = React.forwardRef<HTMLLIElement, React.ComponentProps<"li">>(
  ({ className, ...props }, ref) => <li ref={ref} className={cn("", className)} {...props} />,
);
PaginationItem.displayName = "PaginationItem";

type PaginationLinkProps = {
  isActive?: boolean;
  disabled?: boolean;
  size?: "default" | "sm" | "icon";
} & React.ComponentProps<"button">;

const PaginationLink = ({
  className,
  isActive,
  disabled,
  size = "icon",
  type = "button",
  ...props
}: PaginationLinkProps) => (
  <button
    type={type}
    aria-current={isActive ? "page" : undefined}
    disabled={disabled}
    className={cn(
      buttonVariants({
        variant: isActive ? "outline" : "ghost",
        size,
      }),
      "h-8 min-w-8 cursor-pointer px-2 text-xs",
      isActive && "border-primary/40 bg-accent font-semibold text-accent-foreground",
      disabled && "pointer-events-none opacity-45",
      className,
    )}
    {...props}
  />
);
PaginationLink.displayName = "PaginationLink";

type PaginationNavButtonProps = React.ComponentProps<typeof PaginationLink> & {
  label?: string;
};

const PaginationFirst = ({
  className,
  label = "First",
  ...props
}: PaginationNavButtonProps) => (
  <PaginationLink
    aria-label="Go to first page"
    size="sm"
    className={cn("gap-1 pl-2 pr-2", className)}
    {...props}
  >
    <ChevronsLeft className="size-3.5" />
    {label && <span>{label}</span>}
  </PaginationLink>
);
PaginationFirst.displayName = "PaginationFirst";

const PaginationPrevious = ({
  className,
  label = "Previous",
  ...props
}: PaginationNavButtonProps) => (
  <PaginationLink
    aria-label="Go to previous page"
    size="sm"
    className={cn("gap-1 pl-2 pr-2.5", className)}
    {...props}
  >
    <ChevronLeft className="size-3.5" />
    {label && <span>{label}</span>}
  </PaginationLink>
);
PaginationPrevious.displayName = "PaginationPrevious";

const PaginationNext = ({
  className,
  label = "Next",
  ...props
}: PaginationNavButtonProps) => (
  <PaginationLink
    aria-label="Go to next page"
    size="sm"
    className={cn("gap-1 pl-2.5 pr-2", className)}
    {...props}
  >
    {label && <span>{label}</span>}
    <ChevronRight className="size-3.5" />
  </PaginationLink>
);
PaginationNext.displayName = "PaginationNext";

const PaginationLast = ({
  className,
  label = "Last",
  ...props
}: PaginationNavButtonProps) => (
  <PaginationLink
    aria-label="Go to last page"
    size="sm"
    className={cn("gap-1 pl-2 pr-2", className)}
    {...props}
  >
    {label && <span>{label}</span>}
    <ChevronsRight className="size-3.5" />
  </PaginationLink>
);
PaginationLast.displayName = "PaginationLast";

const PaginationEllipsis = ({ className, ...props }: React.ComponentProps<"span">) => (
  <span
    aria-hidden
    className={cn("flex h-8 w-8 items-center justify-center text-muted-foreground", className)}
    {...props}
  >
    <MoreHorizontal className="size-4" />
    <span className="sr-only">More pages</span>
  </span>
);
PaginationEllipsis.displayName = "PaginationEllipsis";

export {
  Pagination,
  PaginationContent,
  PaginationEllipsis,
  PaginationFirst,
  PaginationItem,
  PaginationLast,
  PaginationLink,
  PaginationNext,
  PaginationPrevious,
};
