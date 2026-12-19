namespace Sample;

public static class Program
{
    private static string Greet(string name) => "hello " + name;

    public static void Main() => System.Console.WriteLine(Greet("cs"));
}
