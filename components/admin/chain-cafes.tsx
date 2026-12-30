import Image from "next/image";
import Link from "next/link";
import { Store } from "lucide-react";
import { createClient } from "@/lib/supabase/server";
import { Badge } from "@/components/ui/badge";
import { Button } from "@/components/ui/button";
import { Card, CardContent, CardDescription, CardHeader, CardTitle } from "@/components/ui/card";

interface ChainCafesProps {
  chainId: string;
}

export async function ChainCafes({ chainId }: ChainCafesProps): Promise<React.JSX.Element> {
  const supabase = await createClient();
  const { data: cafes, error } = await supabase
    .from("Cafe")
    .select("id, name, address, image_url, is_active, reward_code")
    .eq("chain_id", chainId)
    .order("name", { ascending: true })
    .order("id", { ascending: true });

  const count = cafes?.length ?? 0;

  return (
    <Card>
      <CardHeader>
        <div className="flex flex-wrap items-start justify-between gap-3">
          <div className="space-y-1.5">
            <CardTitle>Cafés in this chain{error ? "" : ` (${count})`}</CardTitle>
            <CardDescription>Select a café to edit its details.</CardDescription>
          </div>
          {count > 0 && (
            <Button asChild variant="outline" size="sm">
              <Link href={`/admin/cafes?chain=${chainId}`}>Open in Cafés</Link>
            </Button>
          )}
        </div>
      </CardHeader>
      <CardContent>
        {error ? (
          <p role="alert" className="text-sm text-destructive">
            Could not load this chain&apos;s cafés. Refresh the page to try again.
          </p>
        ) : count === 0 ? (
          <p className="py-4 text-center text-sm text-muted-foreground">
            No cafés belong to this chain yet. Choose this chain when editing a café to add it here.
          </p>
        ) : (
          <ul className="max-h-[32rem] divide-y overflow-y-auto rounded-lg border">
            {cafes?.map((cafe) => (
              <li key={cafe.id}>
                <Link
                  href={`/admin/cafes/${cafe.id}`}
                  className="flex items-center gap-3 p-3 transition-colors hover:bg-muted/50 focus-visible:outline-2 focus-visible:-outline-offset-2 focus-visible:outline-ring active:bg-muted"
                >
                  {cafe.image_url ? (
                    <Image
                      src={cafe.image_url}
                      alt=""
                      width={40}
                      height={40}
                      unoptimized
                      className="h-10 w-10 shrink-0 rounded-md border bg-muted object-cover"
                    />
                  ) : (
                    <span className="flex h-10 w-10 shrink-0 items-center justify-center rounded-md border bg-muted text-muted-foreground">
                      <Store aria-hidden="true" className="h-5 w-5" />
                    </span>
                  )}
                  <span className="min-w-0 flex-1 [overflow-wrap:anywhere]">
                    <span className="block text-sm font-medium">{cafe.name}</span>
                    {cafe.address && (
                      <span className="block text-xs text-muted-foreground">{cafe.address}</span>
                    )}
                    {cafe.reward_code && (
                      <span className="block text-xs text-muted-foreground">
                        Reward code: <span className="font-mono">{cafe.reward_code}</span>
                      </span>
                    )}
                  </span>
                  <Badge variant={cafe.is_active ? "default" : "secondary"} className="shrink-0">
                    {cafe.is_active ? "Active" : "Inactive"}
                  </Badge>
                </Link>
              </li>
            ))}
          </ul>
        )}
      </CardContent>
    </Card>
  );
}
