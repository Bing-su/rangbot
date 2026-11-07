using System;
using System.ComponentModel;
using System.Drawing;
using System.Runtime.InteropServices;

namespace Rangbot.ActPlugin;

// Reuse a top-down DIB instead of allocating a GDI bitmap for every animation frame.
internal sealed class LayeredSurface : IDisposable
{
    private IntPtr context;
    private IntPtr bitmap;
    private IntPtr previous;
    private IntPtr pixels;
    private Size size;

    internal Size Dimensions => size;

    internal void Update(IntPtr window, Point location, Size nextSize, byte[] bgra)
    {
        if (size != nextSize)
        {
            Dispose();
            context = CreateCompatibleDC(IntPtr.Zero);
            BitmapInfo info = new() { Header = new BitmapHeader { Size = 40, Width = nextSize.Width, Height = -nextSize.Height, Planes = 1, BitCount = 32 } };
            bitmap = CreateDIBSection(context, ref info, 0, out pixels, IntPtr.Zero, 0);
            if (context == IntPtr.Zero || bitmap == IntPtr.Zero) { Dispose(); throw new Win32Exception(); }
            IntPtr selected = SelectObject(context, bitmap);
            if (selected == IntPtr.Zero || selected == new IntPtr(-1)) { Dispose(); throw new Win32Exception(); }
            previous = selected;
            size = nextSize;
        }
        Marshal.Copy(bgra, 0, pixels, bgra.Length);
        Present(window, location);
    }

    internal void Present(IntPtr window, Point location)
    {
        if (bitmap == IntPtr.Zero)
        {
            return;
        }

        Point source = Point.Empty;
        Blend blend = new() { Alpha = 255, Format = 1 };
        if (!UpdateLayeredWindow(window, IntPtr.Zero, ref location, ref size, context, ref source, 0, ref blend, 2))
        {
            throw new Win32Exception();
        }
    }

    public void Dispose()
    {
        if (previous != IntPtr.Zero)
        {
            SelectObject(context, previous);
        }

        if (bitmap != IntPtr.Zero)
        {
            DeleteObject(bitmap);
        }

        if (context != IntPtr.Zero)
        {
            DeleteDC(context);
        }

        context = bitmap = previous = pixels = IntPtr.Zero;
        size = Size.Empty;
    }

    [StructLayout(LayoutKind.Sequential, Pack = 1)]
    private struct Blend { internal byte Operation; internal byte Flags; internal byte Alpha; internal byte Format; }
    [StructLayout(LayoutKind.Sequential)]
    private struct BitmapHeader
    {
        internal uint Size; internal int Width; internal int Height; internal ushort Planes; internal ushort BitCount;
        internal uint Compression; internal uint ImageSize; internal int XPixels; internal int YPixels; internal uint ColorsUsed; internal uint ColorsImportant;
    }
    [StructLayout(LayoutKind.Sequential)]
    private struct BitmapInfo { internal BitmapHeader Header; internal uint Color; }
    [DllImport("gdi32.dll", ExactSpelling = true)] private static extern IntPtr CreateCompatibleDC(IntPtr device);
    [DllImport("gdi32.dll", ExactSpelling = true)] private static extern IntPtr CreateDIBSection(IntPtr device, ref BitmapInfo info, uint usage, out IntPtr bits, IntPtr section, uint offset);
    [DllImport("gdi32.dll", ExactSpelling = true)] private static extern IntPtr SelectObject(IntPtr device, IntPtr value);
    [DllImport("gdi32.dll", ExactSpelling = true)][return: MarshalAs(UnmanagedType.Bool)] private static extern bool DeleteObject(IntPtr value);
    [DllImport("gdi32.dll", ExactSpelling = true)][return: MarshalAs(UnmanagedType.Bool)] private static extern bool DeleteDC(IntPtr device);
    [DllImport("user32.dll", ExactSpelling = true, SetLastError = true)]
    [return: MarshalAs(UnmanagedType.Bool)]
    private static extern bool UpdateLayeredWindow(IntPtr window, IntPtr target, ref Point position, ref Size dimensions, IntPtr source, ref Point origin, uint key, ref Blend blend, uint flags);
}
