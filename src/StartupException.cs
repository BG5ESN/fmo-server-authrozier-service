namespace Sas;

/// <summary>
/// A configuration or environment problem found while starting up.
/// The message is written for the operator (bilingual, names the offending
/// setting and what to change) and is printed without a stack trace.
/// </summary>
public sealed class StartupException : Exception
{
    public StartupException(string message, Exception? inner = null) : base(message, inner)
    {
    }
}
