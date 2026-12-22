import * as React from "react";

import { Button } from "@/components/ui/button";
import { Tooltip, TooltipContent, TooltipTrigger } from "@/components/ui/tooltip";
import { cn } from "@/lib/utils";

interface MessageProps extends React.ComponentProps<"div"> {
  from: "user" | "assistant";
}

const Message = ({ from, className, ...props }: MessageProps) => (
  <div
    data-role={from}
    className={cn(
      "group flex w-full gap-3",
      from === "user" ? "flex-row-reverse" : "flex-row",
      className,
    )}
    {...props}
  />
);

interface MessageAvatarProps extends React.ComponentProps<"div"> {
  from?: "user" | "assistant";
}

const MessageAvatar = ({ from = "assistant", className, ...props }: MessageAvatarProps) => (
  <div
    className={cn(
      "mt-0.5 flex size-8 shrink-0 items-center justify-center rounded-full border",
      from === "user"
        ? "border-primary/20 bg-primary text-primary-foreground"
        : "border-border bg-muted/60 text-foreground",
      className,
    )}
    {...props}
  />
);

interface MessageContentProps extends React.ComponentProps<"div"> {
  from?: "user" | "assistant";
}

const MessageContent = ({ from = "assistant", className, ...props }: MessageContentProps) => (
  <div
    className={cn(
      "min-w-0 space-y-2 text-sm leading-relaxed",
      from === "user"
        ? "max-w-[82%] rounded-2xl rounded-tr-sm bg-primary px-4 py-2.5 text-primary-foreground"
        : "max-w-[90%] flex-1 rounded-2xl rounded-tl-sm border bg-card px-4 py-3 text-card-foreground",
      className,
    )}
    {...props}
  />
);

const MessageActions = ({ className, ...props }: React.ComponentProps<"div">) => (
  <div
    className={cn(
      "flex flex-wrap items-center gap-1 pt-1 text-xs text-muted-foreground",
      className,
    )}
    {...props}
  />
);

interface MessageActionProps extends React.ComponentProps<typeof Button> {
  tooltip?: string;
  label?: string;
}

const MessageAction = ({
  tooltip,
  label,
  className,
  size = "icon",
  variant = "ghost",
  ...props
}: MessageActionProps) => {
  const button = (
    <Button
      type="button"
      size={size}
      variant={variant}
      className={cn("size-7 text-muted-foreground hover:text-foreground", className)}
      aria-label={label ?? tooltip}
      {...props}
    />
  );

  if (!tooltip) return button;
  return (
    <Tooltip>
      <TooltipTrigger asChild>{button}</TooltipTrigger>
      <TooltipContent side="bottom">{tooltip}</TooltipContent>
    </Tooltip>
  );
};

export { Message, MessageAvatar, MessageContent, MessageActions, MessageAction };
