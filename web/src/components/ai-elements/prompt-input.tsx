import { ArrowUp, Loader2, Square } from "lucide-react";
import * as React from "react";

import { Button } from "@/components/ui/button";
import { Textarea } from "@/components/ui/textarea";
import { cn } from "@/lib/utils";

interface PromptInputProps extends Omit<React.ComponentProps<"form">, "onSubmit"> {
  onSubmitPrompt: () => void;
}

const PromptInput = ({ onSubmitPrompt, className, ...props }: PromptInputProps) => (
  <form
    onSubmit={(e) => {
      e.preventDefault();
      onSubmitPrompt();
    }}
    className={cn(
      "flex flex-col overflow-hidden rounded-xl border bg-background shadow-xs focus-within:border-ring focus-within:ring-1 focus-within:ring-ring",
      className,
    )}
    {...props}
  />
);

interface PromptInputTextareaProps extends React.ComponentProps<typeof Textarea> {
  onSubmitEnter?: () => void;
}

const PromptInputTextarea = React.forwardRef<HTMLTextAreaElement, PromptInputTextareaProps>(
  ({ className, onKeyDown, onSubmitEnter, rows = 2, ...props }, ref) => (
    <Textarea
      ref={ref}
      rows={rows}
      onKeyDown={(e) => {
        onKeyDown?.(e);
        if (e.defaultPrevented) return;
        if (e.key === "Enter" && !e.shiftKey && !e.nativeEvent.isComposing) {
          e.preventDefault();
          onSubmitEnter?.();
        }
      }}
      className={cn(
        "max-h-40 min-h-[52px] resize-none border-0 bg-transparent px-4 pt-3 pb-1 text-sm shadow-none focus-visible:ring-0",
        className,
      )}
      {...props}
    />
  ),
);
PromptInputTextarea.displayName = "PromptInputTextarea";

const PromptInputFooter = ({ className, ...props }: React.ComponentProps<"div">) => (
  <div
    className={cn("flex items-center justify-between gap-2 px-3 pt-1 pb-2.5", className)}
    {...props}
  />
);

const PromptInputTools = ({ className, ...props }: React.ComponentProps<"div">) => (
  <div className={cn("flex min-w-0 flex-wrap items-center gap-1.5", className)} {...props} />
);

interface PromptInputSubmitProps extends React.ComponentProps<typeof Button> {
  status?: "ready" | "streaming";
  onStop?: () => void;
}

const PromptInputSubmit = ({
  status = "ready",
  onStop,
  disabled,
  className,
  ...props
}: PromptInputSubmitProps) => {
  if (status === "streaming") {
    return (
      <Button
        type="button"
        size="icon"
        variant="destructive"
        className={cn("size-8 shrink-0 rounded-lg", className)}
        onClick={onStop}
        aria-label="Stop generation"
        title="Stop generation"
      >
        <Square className="size-3.5 fill-current" />
      </Button>
    );
  }

  return (
    <Button
      type="submit"
      size="icon"
      disabled={disabled}
      className={cn("size-8 shrink-0 rounded-lg", className)}
      aria-label="Send message"
      title="Send (Enter)"
      {...props}
    >
      {disabled && status !== "ready" ? (
        <Loader2 className="size-4 animate-spin" />
      ) : (
        <ArrowUp className="size-4" />
      )}
    </Button>
  );
};

export {
  PromptInput,
  PromptInputTextarea,
  PromptInputFooter,
  PromptInputTools,
  PromptInputSubmit,
};
