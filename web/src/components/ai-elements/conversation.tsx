import { ArrowDown } from "lucide-react";
import * as React from "react";

import { Button } from "@/components/ui/button";
import { ScrollArea } from "@/components/ui/scroll-area";
import { cn } from "@/lib/utils";

interface ConversationContextValue {
  isAtBottom: boolean;
  scrollToBottom: (behavior?: ScrollBehavior) => void;
}

const ConversationContext = React.createContext<ConversationContextValue | null>(null);

function useConversation() {
  const ctx = React.useContext(ConversationContext);
  if (!ctx) {
    throw new Error("Conversation subcomponents must be used within Conversation.");
  }
  return ctx;
}

const Conversation = ({
  className,
  children,
  ...props
}: React.ComponentProps<"div">) => {
  const rootRef = React.useRef<HTMLDivElement | null>(null);
  const viewportRef = React.useRef<HTMLDivElement | null>(null);
  const [isAtBottom, setIsAtBottom] = React.useState(true);

  const getViewport = React.useCallback(() => {
    if (!viewportRef.current && rootRef.current) {
      viewportRef.current = rootRef.current.querySelector<HTMLDivElement>(
        "[data-radix-scroll-area-viewport]",
      );
    }
    return viewportRef.current;
  }, []);

  const scrollToBottom = React.useCallback(
    (behavior: ScrollBehavior = "smooth") => {
      const vp = getViewport();
      if (!vp) return;
      vp.scrollTo({ top: vp.scrollHeight, behavior });
      setIsAtBottom(true);
    },
    [getViewport],
  );

  React.useEffect(() => {
    const vp = getViewport();
    if (!vp) return;
    const handleScroll = () => {
      const distance = vp.scrollHeight - vp.scrollTop - vp.clientHeight;
      setIsAtBottom(distance < 48);
    };
    vp.addEventListener("scroll", handleScroll, { passive: true });
    return () => vp.removeEventListener("scroll", handleScroll);
  }, [getViewport]);

  const value = React.useMemo<ConversationContextValue>(
    () => ({ isAtBottom, scrollToBottom }),
    [isAtBottom, scrollToBottom],
  );

  return (
    <ConversationContext.Provider value={value}>
      <div
        ref={rootRef}
        className={cn("relative flex min-h-0 flex-1 flex-col overflow-hidden", className)}
        {...props}
      >
        <ScrollArea className="h-full min-h-0 flex-1">{children}</ScrollArea>
      </div>
    </ConversationContext.Provider>
  );
};

const ConversationContent = ({
  className,
  children,
  ...props
}: React.ComponentProps<"div">) => {
  const { isAtBottom, scrollToBottom } = useConversation();
  const contentRef = React.useRef<HTMLDivElement | null>(null);

  React.useEffect(() => {
    if (!isAtBottom) return;
    scrollToBottom("auto");
  }, [children, isAtBottom, scrollToBottom]);

  return (
    <div
      ref={contentRef}
      className={cn("mx-auto flex w-full max-w-4xl flex-col gap-5 p-4 md:p-6", className)}
      {...props}
    >
      {children}
    </div>
  );
};

interface ConversationEmptyStateProps extends React.ComponentProps<"div"> {
  icon?: React.ReactNode;
  title?: string;
  description?: string;
}

const ConversationEmptyState = ({
  icon,
  title = "Start a conversation",
  description = "Ask a question to begin.",
  className,
  children,
  ...props
}: ConversationEmptyStateProps) => (
  <div
    className={cn(
      "flex flex-1 flex-col items-center justify-center gap-3 px-6 py-16 text-center",
      className,
    )}
    {...props}
  >
    {icon && (
      <div className="flex size-11 items-center justify-center rounded-xl border bg-muted/40 text-muted-foreground">
        {icon}
      </div>
    )}
    <div className="space-y-1">
      <h3 className="text-sm font-semibold text-foreground">{title}</h3>
      <p className="max-w-md text-xs text-muted-foreground">{description}</p>
    </div>
    {children}
  </div>
);

const ConversationScrollButton = ({
  className,
  ...props
}: React.ComponentProps<typeof Button>) => {
  const { isAtBottom, scrollToBottom } = useConversation();
  if (isAtBottom) return null;
  return (
    <Button
      type="button"
      size="icon"
      variant="outline"
      className={cn(
        "absolute bottom-4 left-1/2 z-10 size-8 -translate-x-1/2 rounded-full bg-background/95 shadow-md backdrop-blur",
        className,
      )}
      onClick={() => scrollToBottom("smooth")}
      aria-label="Scroll to bottom"
      {...props}
    >
      <ArrowDown className="size-4" />
    </Button>
  );
};

export {
  Conversation,
  ConversationContent,
  ConversationEmptyState,
  ConversationScrollButton,
  useConversation,
};
