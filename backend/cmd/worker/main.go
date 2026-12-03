package main

import (
"context"
"flag"
"log"
"os"
	"github.com/joho/godotenv"
"path/filepath"
"strings"
"time"

"github.com/brannonlong82-spec/title_quest/backend/internal/importer"
"github.com/jackc/pgx/v5/pgxpool"
)

func main() {
	_ = godotenv.Load()
interval := flag.Duration("interval", 0, "Optional polling interval (e.g. 6h). 0 runs once and exits.")
flag.Parse()

ctx := context.Background()

// Default to local feed file; override with comma-separated EVENT_FEED_SOURCES URLs in production
feedSourcesEnv := os.Getenv("EVENT_FEED_SOURCES")
if feedSourcesEnv == "" {
feedSourcesEnv = filepath.Join("..", "rules_data", "upcoming_trials_feed.json")
}
sources := strings.Split(feedSourcesEnv, ",")

var pool *pgxpool.Pool
if dbURL := os.Getenv("DATABASE_URL"); dbURL != "" {
p, err := pgxpool.New(ctx, dbURL)
if err != nil {
log.Fatalf("Failed to connect to PostgreSQL: %v", err)
}
defer p.Close()
pool = p
log.Println("Worker connected to PostgreSQL")
} else {
log.Println("DATABASE_URL not set — running in dry-run validation mode")
}

runSync := func() {
log.Printf("Starting Title Quest event sync across %d source(s)...", len(sources))
for _, rawSrc := range sources {
src := strings.TrimSpace(rawSrc)
if src == "" {
continue
}

var trials []importer.ImportedTrial
var err error

if strings.HasSuffix(strings.ToLower(src), ".ics") {
trials, err = importer.FetchICalFeed(ctx, src, "Partner Club", "MO", []string{"agility", "rally"})
} else {
trials, err = importer.FetchJSONFeed(ctx, src)
}

if err != nil {
log.Printf("[ERROR] Failed importing %s: %v", src, err)
continue
}

if pool != nil {
stats, err := importer.UpsertTrials(ctx, pool, trials)
if err != nil {
log.Printf("[ERROR] DB upsert failed for %s: %v", src, err)
continue
}
log.Printf("[OK] %s -> Fetched: %d, Upserted: %d, Skipped: %d", src, stats.Fetched, stats.Upserted, stats.Skipped)
} else {
log.Printf("[DRY-RUN OK] %s -> Validated %d trials (first: %q on %s)",
src, len(trials), trials[0].Title, trials[0].StartDate)
}
}
}

runSync()

if *interval > 0 {
log.Printf("Worker entering scheduled loop every %s", *interval)
ticker := time.NewTicker(*interval)
defer ticker.Stop()
for range ticker.C {
runSync()
}
}
}