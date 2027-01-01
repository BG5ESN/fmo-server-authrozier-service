using System.Text.Json;
using Sas.certs;
using Sas.Logging;

namespace Sas.Trust;

public sealed class RootCaStore
{
    private readonly List<RootCaCert> _roots = new();

    public IReadOnlyList<RootCaCert> AllRoots => _roots;

    public RootCaStore(string rootsDir)
    {
        TrySeedBuiltinRoots(rootsDir);
        LoadRoots(rootsDir);
    }

    private static void TrySeedBuiltinRoots(string rootsDir)
    {
        var builtinDir = FindBuiltinDir();
        if (builtinDir == null)
            return;

        if (!Directory.Exists(builtinDir))
            return;

        try
        {
            Directory.CreateDirectory(rootsDir);
        }
        catch (Exception ex)
        {
            throw new StartupException(
                $"无法创建根证书目录 {rootsDir}（{ex.Message}）。请检查 trust.rootsDir 配置（或 --roots-dir）与目录权限。" +
                $" / Cannot create roots directory {rootsDir} ({ex.Message}). " +
                $"Check trust.rootsDir (--roots-dir) and its permissions.", ex);
        }

        var anyCopied = false;
        foreach (var file in Directory.GetFiles(builtinDir, "*.json"))
        {
            var dest = Path.Combine(rootsDir, Path.GetFileName(file));
            if (!File.Exists(dest))
            {
                try
                {
                    File.Copy(file, dest);
                }
                catch (Exception ex)
                {
                    throw new StartupException(
                        $"无法写入内置根证书到 {dest}（{ex.Message}）。请检查 {rootsDir} 的写权限与磁盘空间。" +
                        $" / Cannot write the built-in root CA to {dest} ({ex.Message}). " +
                        $"Check write permission and free space in {rootsDir}.", ex);
                }

                Logger.Info($"Seeded Root CA: {Path.GetFileName(dest)}");
                anyCopied = true;
            }
        }

        if (anyCopied)
            Logger.Info("Built-in Root CA(s) copied to roots directory.");
    }

    private static string? FindBuiltinDir()
    {
        var candidates = new List<string>();

        // Docker image location
        candidates.Add("/app/builtin/roots");

        // Extracted alongside executable (single-file publish)
        var baseDir = AppContext.BaseDirectory;
        if (baseDir != null)
        {
            candidates.Add(Path.Combine(baseDir, "builtin", "roots"));
        }

        // Working directory (dev mode)
        candidates.Add(Path.Combine(Directory.GetCurrentDirectory(), "builtin", "roots"));

        foreach (var dir in candidates)
        {
            if (Directory.Exists(dir))
                return dir;
        }

        return null;
    }

    private void LoadRoots(string rootsDir)
    {
        if (!Directory.Exists(rootsDir))
        {
            Logger.Warn($"Roots directory not found: {rootsDir}");
            return;
        }

        var files = Directory.GetFiles(rootsDir, "*.json");
        foreach (var file in files)
        {
            try
            {
                var json = JsonDocument.Parse(File.ReadAllText(file)).RootElement;
                var root = RootCaCert.FromJson(json);

                if (!root.VerifySelfSignature())
                {
                    Logger.Error($"Root CA self-signature failed: {file}");
                    continue;
                }

                var now = DateTimeOffset.UtcNow.ToUnixTimeSeconds();
                var fp = root.FingerprintPrefix();
                if (root.IsExpired(now))
                    Logger.Warn($"Root CA expired: sn={root.Sn} fp={fp} name=\"{LogSafe.Format(root.SubjectName)}\" exp={root.Exp}");
                if (root.PathLen < 1)
                    Logger.Warn($"Root CA pathLen invalid: sn={root.Sn} fp={fp} pathLen={root.PathLen}");

                _roots.Add(root);
                Logger.Info($"Loaded Root CA: sn={root.Sn} fp={fp} name=\"{LogSafe.Format(root.SubjectName)}\" keyId={LogSafe.Format(root.KeyId)}");
            }
            catch (Exception ex)
            {
                Logger.Error($"Failed to load Root CA {file}: {ex.Message}");
            }
        }

        Logger.Info($"Root CA store initialized with {_roots.Count} root(s)");
    }

    public RootCaCert? FindIssuer(IntermediateCaCert intermediate)
    {
        foreach (var root in _roots)
        {
            if (intermediate.IssuerSn == root.Sn &&
                intermediate.IssuerPubKey.AsSpan().SequenceEqual(root.SubjectPubKey) &&
                intermediate.VerifyBy(root))
            {
                return root;
            }
        }
        return null;
    }
}