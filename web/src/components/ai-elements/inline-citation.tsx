import { ArrowLeft, ArrowRight, ExternalLink } from "lucide-react";
import * as React from "react";

import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { HoverCard, HoverCardContent, HoverCardTrigger } from "@/components/ui/hover-card";
import { cn } from "@/lib/utils";

interface CarouselContextValue {
  index: number;
  count: number;
  setCount: (count: number) => void;
  prev: () => void;
  next: () => void;
}

const CarouselContext = React.createContext<CarouselContextValue | null>(null);

function useInlineCitationCarousel() {
  const ctx = React.useContext(CarouselContext);
  if (!ctx) {
    throw new Error("InlineCitation carousel subcomponents must be used within InlineCitationCarousel.");
  }
  return ctx;
}

function getHostname(url?: string | null): string {
  if (!url) return "source";
  try {
    return new URL(url).hostname.replace(/^www\./, "");
  } catch {
    return "source";
  }
}

const InlineCitation = ({ className, ...props }: React.ComponentProps<"span">) => (
  <span className={cn("inline items-center gap-1 align-baseline", className)} {...props} />
);

const InlineCitationText = ({ className, ...props }: React.ComponentProps<"span">) => (
  <span className={cn("transition-colors", className)} {...props} />
);

const InlineCitationCard = ({
  openDelay = 150,
  closeDelay = 100,
  ...props
}: React.ComponentProps<typeof HoverCard>) => (
  <HoverCard openDelay={openDelay} closeDelay={closeDelay} {...props} />
);

interface InlineCitationCardTriggerProps extends React.ComponentProps<typeof Badge> {
  sources: Array<string | null | undefined>;
}

const InlineCitationCardTrigger = React.forwardRef<
  HTMLButtonElement,
  InlineCitationCardTriggerProps
>(({ sources, className, children, ...props }, ref) => {
  const validUrls = sources.filter((u): u is string => Boolean(u));
  const primary = validUrls.length > 0 ? getHostname(validUrls[0]) : "source";
  const extraCount = Math.max(0, sources.length - 1);

  return (
    <HoverCardTrigger asChild>
      <button
        ref={ref}
        type="button"
        className="ml-1 inline-flex cursor-pointer align-middle focus-visible:outline-none focus-visible:ring-1 focus-visible:ring-ring rounded-full"
      >
        <Badge
          variant="secondary"
          className={cn(
            "inline-flex items-center gap-1 rounded-full px-1.5 py-0 text-[10px] font-medium hover:bg-accent",
            className,
          )}
          {...props}
        >
          {children ?? (
            <>
              <span className="max-w-[120px] truncate">{primary}</span>
              {extraCount > 0 && <span className="text-muted-foreground">+{extraCount}</span>}
            </>
          )}
        </Badge>
      </button>
    </HoverCardTrigger>
  );
});
InlineCitationCardTrigger.displayName = "InlineCitationCardTrigger";

const InlineCitationCardBody = React.forwardRef<
  React.ComponentRef<typeof HoverCardContent>,
  React.ComponentPropsWithoutRef<typeof HoverCardContent>
>(({ className, ...props }, ref) => (
  <HoverCardContent
    ref={ref}
    align="start"
    className={cn("relative w-80 overflow-hidden p-0", className)}
    {...props}
  />
));
InlineCitationCardBody.displayName = "InlineCitationCardBody";

const InlineCitationCarousel = ({
  className,
  children,
  ...props
}: React.ComponentProps<"div">) => {
  const [index, setIndex] = React.useState(0);
  const [count, setCount] = React.useState(0);

  const prev = React.useCallback(() => {
    setIndex((i) => (count > 0 ? (i - 1 + count) % count : 0));
  }, [count]);

  const next = React.useCallback(() => {
    setIndex((i) => (count > 0 ? (i + 1) % count : 0));
  }, [count]);

  React.useEffect(() => {
    if (count > 0 && index >= count) {
      setIndex(0);
    }
  }, [count, index]);

  const value = React.useMemo<CarouselContextValue>(
    () => ({ index, count, setCount, prev, next }),
    [index, count, prev, next],
  );

  return (
    <CarouselContext.Provider value={value}>
      <div className={cn("w-full", className)} {...props}>
        {children}
      </div>
    </CarouselContext.Provider>
  );
};

const InlineCitationCarouselContent = ({
  className,
  children,
  ...props
}: React.ComponentProps<"div">) => {
  const { index, setCount } = useInlineCitationCarousel();
  const items = React.Children.toArray(children);

  React.useEffect(() => {
    setCount(items.length);
  }, [items.length, setCount]);

  return (
    <div className={cn("w-full", className)} {...props}>
      {items[index] ?? null}
    </div>
  );
};

const InlineCitationCarouselItem = ({
  className,
  ...props
}: React.ComponentProps<"div">) => (
  <div className={cn("space-y-2 p-3.5", className)} {...props} />
);

const InlineCitationCarouselHeader = ({
  className,
  ...props
}: React.ComponentProps<"div">) => (
  <div
    className={cn(
      "flex items-center justify-between gap-2 border-b bg-muted/40 px-3 py-1.5",
      className,
    )}
    {...props}
  />
);

const InlineCitationCarouselIndex = ({
  className,
  ...props
}: React.ComponentProps<"div">) => {
  const { index, count } = useInlineCitationCarousel();
  return (
    <div
      className={cn("text-[11px] font-medium text-muted-foreground tabular-nums", className)}
      {...props}
    >
      {count === 0 ? "0 / 0" : `${index + 1} / ${count}`}
    </div>
  );
};

const InlineCitationCarouselPrev = ({
  className,
  ...props
}: React.ComponentProps<typeof Button>) => {
  const { prev, count } = useInlineCitationCarousel();
  return (
    <Button
      type="button"
      variant="ghost"
      size="icon"
      className={cn("size-6", className)}
      disabled={count <= 1}
      onClick={prev}
      aria-label="Previous citation"
      {...props}
    >
      <ArrowLeft className="size-3.5" />
    </Button>
  );
};

const InlineCitationCarouselNext = ({
  className,
  ...props
}: React.ComponentProps<typeof Button>) => {
  const { next, count } = useInlineCitationCarousel();
  return (
    <Button
      type="button"
      variant="ghost"
      size="icon"
      className={cn("size-6", className)}
      disabled={count <= 1}
      onClick={next}
      aria-label="Next citation"
      {...props}
    >
      <ArrowRight className="size-3.5" />
    </Button>
  );
};

interface InlineCitationSourceProps extends React.ComponentProps<"div"> {
  title?: string;
  url?: string | null;
  description?: string;
}

const InlineCitationSource = ({
  title,
  url,
  description,
  className,
  children,
  ...props
}: InlineCitationSourceProps) => (
  <div className={cn("space-y-1", className)} {...props}>
    {title && <h4 className="line-clamp-2 text-xs font-semibold leading-snug">{title}</h4>}
    {url && (
      <a
        href={url}
        target="_blank"
        rel="noopener noreferrer"
        className="inline-flex max-w-full items-center gap-1 truncate text-[11px] text-primary hover:underline"
      >
        <span className="truncate">{url}</span>
        <ExternalLink className="size-3 shrink-0" />
      </a>
    )}
    {description && (
      <p className="line-clamp-3 text-[11px] leading-relaxed text-muted-foreground">
        {description}
      </p>
    )}
    {children}
  </div>
);

export {
  InlineCitation,
  InlineCitationText,
  InlineCitationCard,
  InlineCitationCardTrigger,
  InlineCitationCardBody,
  InlineCitationCarousel,
  InlineCitationCarouselContent,
  InlineCitationCarouselItem,
  InlineCitationCarouselHeader,
  InlineCitationCarouselIndex,
  InlineCitationCarouselPrev,
  InlineCitationCarouselNext,
  InlineCitationSource,
};
