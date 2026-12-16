import { Space_Grotesk, JetBrains_Mono } from "next/font/google";
import "./globals.css";
import { MotionShell } from "@/components/MotionPrimitives";
import { SiteHeader } from "@/components/SiteHeader";
import { SiteFooter } from "@/components/SiteFooter";

const spaceGrotesk = Space_Grotesk({
  subsets: ["latin"],
  weight: ["400", "500", "600", "700"],
  variable: "--font-space-grotesk",
  display: "swap",
});

const jetbrainsMono = JetBrains_Mono({
  subsets: ["latin"],
  weight: ["400", "500", "600"],
  variable: "--font-jetbrains-mono",
  display: "swap",
});

export const metadata = {
  metadataBase: new URL("https://lumestead.app"),
  title: {
    default: "Lumestead | Your Memories. Your Storage. Your Rules.",
    template: "%s | Lumestead",
  },
  description:
    "Open-source photo and video library manager for Windows and Android powered directly by your own GitHub repositories and Google Drive accounts.",
  icons: {
    icon: "/lumestead-mark.svg",
    apple: "/lumestead-icon.png",
  },
  openGraph: {
    title: "Lumestead | Your Memories. Your Storage. Your Rules.",
    description:
      "Own your photo archive without subscriptions or middleman media servers. Download Lumestead for Windows and Android.",
    type: "website",
    siteName: "Lumestead",
    images: [
      {
        url: "/screenshots/desktop_library_dark.png",
        width: 1280,
        height: 800,
        alt: "Lumestead desktop photo library",
      },
    ],
  },
};

export default function RootLayout({ children }) {
  return (
    <html
      lang="en"
      className={`${spaceGrotesk.variable} ${jetbrainsMono.variable}`}
    >
      <body className="flex min-h-[100dvh] flex-col bg-obsidian text-chalk antialiased">
        <MotionShell>
          <SiteHeader />
          <main id="main-content" tabIndex={-1} className="flex-1 outline-none">
            {children}
          </main>
          <SiteFooter />
        </MotionShell>
      </body>
    </html>
  );
}
