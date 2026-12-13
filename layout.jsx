import './globals.css';
import Link from 'next/link';
import { CartProvider } from '../components/CartContext';
import ChatShortcut from '../components/ChatShortcut';

export const metadata = {
  title: 'Planora Market',
  description: 'Planners, designs, videos and graphics.',
};

export default function RootLayout({ children }) {
  return (
    <html lang="en">
      <body>
        <CartProvider>
          <div className="notice">Planners, Designs, Videos &amp; Graphics · All In One Shop</div>
          <header className="wrap header">
            <Link className="brand" href="/">
              <span className="bow">🎀</span>
              <span>
                <strong>Planora Market</strong>
                <small>PLANNERS, DESIGNS, VIDEOS &amp; GRAPHICS · ALL IN ONE SHOP</small>
              </span>
            </Link>
            <nav className="nav">
              <Link href="/">Home</Link>
              <Link href="/products">Products</Link>
              <Link href="/cart">Cart</Link>
              <Link href="/contact">Contact</Link>
            </nav>
          </header>
          {children}
          <ChatShortcut />
          <footer className="footer">
            <p>Planora Market - Instant Download For Digital Products - Custom Delivery For Services</p>
            <p>No Physical Product Will Be Shipped For Digital Products</p>
            <Link href="/admin">Creator Login</Link>
          </footer>
        </CartProvider>
      </body>
    </html>
  );
}