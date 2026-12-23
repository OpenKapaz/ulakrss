import * as React from "react";

import { Button } from "@/components/ui/button";
import {
  Command,
  CommandEmpty,
  CommandGroup,
  CommandInput,
  CommandItem,
  CommandList,
} from "@/components/ui/command";
import { Popover, PopoverContent, PopoverTrigger } from "@/components/ui/popover";
import { ScrollArea } from "@/components/ui/scroll-area";
import { cn } from "@/lib/utils";

const ModelSelector = Popover;

const ModelSelectorTrigger = React.forwardRef<
  React.ComponentRef<typeof Button>,
  React.ComponentProps<typeof Button>
>(({ className, variant = "outline", size = "sm", ...props }, ref) => (
  <PopoverTrigger asChild>
    <Button
      ref={ref}
      type="button"
      variant={variant}
      size={size}
      className={cn("h-8 gap-1.5 px-2.5 text-xs font-medium", className)}
      {...props}
    />
  </PopoverTrigger>
));
ModelSelectorTrigger.displayName = "ModelSelectorTrigger";

const ModelSelectorContent = React.forwardRef<
  React.ComponentRef<typeof PopoverContent>,
  React.ComponentPropsWithoutRef<typeof PopoverContent>
>(({ className, align = "start", children, ...props }, ref) => (
  <PopoverContent
    ref={ref}
    align={align}
    side="top"
    collisionPadding={12}
    className={cn("w-auto min-w-[18rem] max-w-[min(26rem,calc(100vw-2rem))] p-0", className)}
    {...props}
  >
    <Command>{children}</Command>
  </PopoverContent>
));
ModelSelectorContent.displayName = "ModelSelectorContent";

const ModelSelectorInput = ({
  className,
  placeholder = "Search agents & models...",
  ...props
}: React.ComponentProps<typeof CommandInput>) => (
  <CommandInput placeholder={placeholder} className={cn("h-8 text-xs", className)} {...props} />
);

const ModelSelectorList = ({
  className,
  children,
  ...props
}: React.ComponentProps<typeof CommandList>) => (
  <CommandList className={cn("max-h-none overflow-hidden", className)} {...props}>
    <ScrollArea className="max-h-64">{children}</ScrollArea>
  </CommandList>
);

const ModelSelectorEmpty = CommandEmpty;
const ModelSelectorGroup = CommandGroup;
const ModelSelectorItem = CommandItem;

const ModelSelectorName = ({ className, ...props }: React.ComponentProps<"span">) => (
  <span className={cn("min-w-0 flex-1 whitespace-normal break-words", className)} {...props} />
);

export {
  ModelSelector,
  ModelSelectorTrigger,
  ModelSelectorContent,
  ModelSelectorInput,
  ModelSelectorList,
  ModelSelectorEmpty,
  ModelSelectorGroup,
  ModelSelectorItem,
  ModelSelectorName,
};
