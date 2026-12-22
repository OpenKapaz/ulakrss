import { Download, FileCode2, FileUp } from "lucide-react";
import { type ChangeEvent, type FormEvent, useRef, useState } from "react";

import { apiClient } from "@/api";
import { Button } from "@/components/ui/button";
import {
  Card,
  CardContent,
  CardDescription,
  CardHeader,
  CardTitle,
} from "@/components/ui/card";
import { Textarea } from "@/components/ui/textarea";

interface OpmlViewProps {
  subscriptionCount: number;
  onReload: () => Promise<void>;
  onNotice: (msg: string) => void;
}

export function OpmlView({ subscriptionCount, onReload, onNotice }: OpmlViewProps) {
  const [opmlXml, setOpmlXml] = useState("");
  const [importing, setImporting] = useState(false);
  const [exporting, setExporting] = useState(false);
  const opmlFileInputRef = useRef<HTMLInputElement | null>(null);

  async function handleOpmlImport(e: FormEvent) {
    e.preventDefault();
    if (!opmlXml.trim()) return;
    setImporting(true);
    try {
      const res = await apiClient.importOpml(opmlXml);
      setOpmlXml("");
      await onReload();
      onNotice(
        `OPML import complete: ${res.imported} added, ${res.skipped_existing} existing, ${res.rejected_ssrf} rejected.`,
      );
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setImporting(false);
    }
  }

  async function handleOpmlFileChange(e: ChangeEvent<HTMLInputElement>) {
    const file = e.target.files?.[0];
    e.target.value = "";
    if (!file) return;
    setImporting(true);
    try {
      const text = await file.text();
      if (!text.trim()) {
        onNotice("Selected OPML file is empty.");
        return;
      }
      const res = await apiClient.importOpml(text);
      setOpmlXml("");
      await onReload();
      onNotice(
        `Imported "${file.name}": ${res.imported} added, ${res.skipped_existing} existing, ${res.rejected_ssrf} rejected.`,
      );
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setImporting(false);
    }
  }

  async function handleOpmlExport() {
    setExporting(true);
    try {
      const blob = await apiClient.downloadBlob("/api/v1/subscriptions/export/opml");
      const url = URL.createObjectURL(blob);
      const link = document.createElement("a");
      link.href = url;
      link.download = "ulakrss-subscriptions.opml";
      link.click();
      URL.revokeObjectURL(url);
      onNotice(`Exported ${subscriptionCount} subscription(s) to OPML.`);
    } catch (err) {
      onNotice((err as Error).message);
    } finally {
      setExporting(false);
    }
  }

  return (
    <div className="grid gap-6 lg:grid-cols-2">
      <Card>
        <CardHeader>
          <div className="flex items-center gap-2">
            <FileUp className="size-4 text-muted-foreground" />
            <CardTitle className="text-base">Import OPML 2.0</CardTitle>
          </div>
          <CardDescription className="text-xs">
            Upload an <code>.opml</code> / <code>.xml</code> file or paste raw OPML XML to migrate
            subscriptions into UlakRSS.
          </CardDescription>
        </CardHeader>
        <CardContent>
          <form onSubmit={handleOpmlImport} className="space-y-4">
            <Textarea
              rows={8}
              placeholder="Paste OPML 2.0 XML here..."
              value={opmlXml}
              onChange={(e) => setOpmlXml(e.target.value)}
            />
            <div className="flex flex-wrap gap-2">
              <input
                ref={opmlFileInputRef}
                type="file"
                accept=".opml,.xml,text/xml,application/xml"
                className="hidden"
                onChange={(e) => void handleOpmlFileChange(e)}
              />
              <Button
                type="button"
                variant="outline"
                size="sm"
                disabled={importing}
                onClick={() => opmlFileInputRef.current?.click()}
              >
                <FileUp className="size-4" />
                Upload .opml / .xml
              </Button>
              <Button
                type="submit"
                variant="default"
                size="sm"
                disabled={importing || !opmlXml.trim()}
              >
                <FileUp className="size-4" />
                Import Pasted XML
              </Button>
            </div>
          </form>
        </CardContent>
      </Card>

      <Card className="h-fit">
        <CardHeader>
          <div className="flex items-center gap-2">
            <FileCode2 className="size-4 text-muted-foreground" />
            <CardTitle className="text-base">Export OPML 2.0</CardTitle>
          </div>
          <CardDescription className="text-xs">
            Download a portable OPML backup of your {subscriptionCount} active subscription(s).
          </CardDescription>
        </CardHeader>
        <CardContent>
          <Button type="button" variant="outline" disabled={exporting} onClick={handleOpmlExport}>
            <Download className="size-4" />
            {exporting ? "Exporting..." : "Download ulakrss-subscriptions.opml"}
          </Button>
        </CardContent>
      </Card>
    </div>
  );
}
