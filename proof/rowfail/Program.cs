// l513m (Main, 06:41): the claim that a failing catalogue row lands whole, proved on Windows rather than described. One row is made to fail after its
// product row has already been written - the exact shape of the failure the runs hit - and the program prints what the shelf actually holds afterwards.
using Microsoft.Data.Sqlite;
using Pharmacy.Core;

string outDir = args.Length > 0 ? args[0] : ".";
Directory.CreateDirectory(outDir);
string dbPath = Path.Combine(outDir, "rowfail-trial.db");
foreach (var f in new[] { dbPath, dbPath + "-wal", dbPath + "-shm" }) { try { File.Delete(f); } catch { } }

using var db = new PharmacyDb(dbPath);
// The forced failure: the catalogue_trial insert for one named product aborts. Everything before it in that row has already been written, which is
// exactly the half-imported state the shelf must not keep.
using (var c = new SqliteConnection("Data Source=" + dbPath))
{
    c.Open();
    using var cmd = c.CreateCommand();
    // catalog_trial is created by the import itself, not by opening the database, so the probe creates it here first - same definition as the importer's.
    cmd.CommandText = "CREATE TABLE IF NOT EXISTS catalog_trial(product TEXT PRIMARY KEY REFERENCES products(id));"
                   + "CREATE TRIGGER rowfail_probe BEFORE INSERT ON catalog_trial WHEN NEW.product IN (SELECT id FROM products WHERE name LIKE '%Effaclar Duo+ M%') BEGIN SELECT RAISE(ABORT,'forced failure for the proof'); END;";
    cmd.ExecuteNonQuery();
}

var result = db.EnsureCatalogSeeded(args.Length > 1 ? args[1] : "catalog-seed.db");
Console.WriteLine($"IMPORT ran={result.Ran} items={result.Items} kept={result.Kept} skipped={result.Skipped}");

long Count(string sql)
{
    using var c = new SqliteConnection("Data Source=" + dbPath);
    c.Open();
    using var cmd = c.CreateCommand();
    cmd.CommandText = sql;
    return Convert.ToInt64(cmd.ExecuteScalar());
}
long products = Count("SELECT count(*) FROM products");
long noBatch = Count("SELECT count(*) FROM products p WHERE NOT EXISTS(SELECT 1 FROM batches b WHERE b.product=p.id)");
long noPack = Count("SELECT count(*) FROM products p WHERE NOT EXISTS(SELECT 1 FROM batch_pack bp WHERE bp.product=p.id)");
long zeroStock = Count("SELECT count(*) FROM products p WHERE NOT EXISTS(SELECT 1 FROM batches b WHERE b.product=p.id AND b.qty>0)");
long failedRow = Count("SELECT count(*) FROM products WHERE name LIKE '%Effaclar Duo+ M%'");
Console.WriteLine($"SHELF products={products} no_batch={noBatch} no_pack={noPack} no_stock={zeroStock} failed_row_present={failedRow}");
Console.WriteLine(products == result.Items && noBatch == 0 && noPack == 0 && zeroStock == 0 && failedRow == 0
    ? "VERDICT PASS a failed row left nothing behind and every product on the shelf has its pack and its stock"
    : "VERDICT FAIL the shelf does not match the import");
File.WriteAllLines(Path.Combine(outDir, "rowfail.txt"), new[]
{
    $"IMPORT items={result.Items} kept={result.Kept} skipped={result.Skipped}",
    $"SHELF products={products} no_batch={noBatch} no_pack={noPack} no_stock={zeroStock} failed_row_present={failedRow}",
    products == result.Items && noBatch == 0 && noPack == 0 && zeroStock == 0 && failedRow == 0 ? "VERDICT PASS" : "VERDICT FAIL"
});
