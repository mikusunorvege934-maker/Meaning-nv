#!/bin/bash

# Création de la structure de dossiers
mkdir -p prisma
mkdir -p src/{lib,pages/api/{auth,messages,services},components/{layout,home,chat},styles,types}

# 1. package.json
cat > package.json << 'EOF'
{
  "name": "cleaning-service-sp",
  "version": "1.0.0",
  "private": true,
  "scripts": {
    "dev": "next dev",
    "build": "next build",
    "start": "next start",
    "lint": "next lint",
    "postinstall": "prisma generate"
  },
  "dependencies": {
    "@next-auth/prisma-adapter": "^1.0.7",
    "@prisma/client": "^5.8.0",
    "bcryptjs": "^2.4.3",
    "next": "14.0.4",
    "next-auth": "^4.24.5",
    "next-sitemap": "^4.2.3",
    "react": "^18.2.0",
    "react-dom": "^18.2.0",
    "zod": "^3.22.4"
  },
  "devDependencies": {
    "@types/bcryptjs": "^2.4.6",
    "@types/node": "^20.10.5",
    "@types/react": "^18.2.45",
    "@types/react-dom": "^18.2.18",
    "autoprefixer": "^10.4.16",
    "eslint": "^8.56.0",
    "eslint-config-next": "14.0.4",
    "postcss": "^8.4.32",
    "prisma": "^5.8.0",
    "tailwindcss": "^3.4.0",
    "typescript": "^5.3.3"
  }
}
EOF

# 2. tsconfig.json
cat > tsconfig.json << 'EOF'
{
  "compilerOptions": {
    "target": "es5",
    "lib": ["dom", "dom.iterable", "esnext"],
    "allowJs": true,
    "skipLibCheck": true,
    "strict": true,
    "noEmit": true,
    "esModuleInterop": true,
    "module": "esnext",
    "moduleResolution": "bundler",
    "resolveJsonModule": true,
    "isolatedModules": true,
    "jsx": "preserve",
    "incremental": true,
    "paths": {
      "@/*": ["./src/*"]
    }
  },
  "include": ["next-env.d.ts", "**/*.ts", "**/*.tsx"],
  "exclude": ["node_modules"]
}
EOF

# 3. next.config.js
cat > next.config.js << 'EOF'
/** @type {import('next').NextConfig} */
const nextConfig = {
  reactStrictMode: true,
  images: {
    domains: [],
  },
}

module.exports = nextConfig
EOF

# 4. tailwind.config.js
cat > tailwind.config.js << 'EOF'
/** @type {import('tailwindcss').Config} */
module.exports = {
  content: [
    './src/pages/**/*.{js,ts,jsx,tsx,mdx}',
    './src/components/**/*.{js,ts,jsx,tsx,mdx}',
    './src/app/**/*.{js,ts,jsx,tsx,mdx}',
  ],
  theme: {
    extend: {},
  },
  plugins: [],
}
EOF

# 5. postcss.config.js
cat > postcss.config.js << 'EOF'
module.exports = {
  plugins: {
    tailwindcss: {},
    autoprefixer: {},
  },
}
EOF

# 6. .env.local (à remplir plus tard, on met un placeholder)
cat > .env.local << 'EOF'
DATABASE_URL="postgresql://..."
NEXTAUTH_SECRET="..."
NEXTAUTH_URL="http://localhost:3000"
EOF

# 7. prisma/schema.prisma
cat > prisma/schema.prisma << 'EOF'
generator client {
  provider = "prisma-client-js"
}

datasource db {
  provider = "postgresql"
  url      = env("DATABASE_URL")
}

model User {
  id             String    @id @default(cuid())
  email          String    @unique
  password       String
  name           String?
  role           Role      @default(CLIENT)
  createdAt      DateTime  @default(now())
  updatedAt      DateTime  @updatedAt
  serviceRequests ServiceRequest[]
  messages       Message[]
}

model ServiceRequest {
  id          String   @id @default(cuid())
  userId      String
  user        User     @relation(fields: [userId], references: [id])
  serviceType String
  date        DateTime?
  address     String
  notes       String?
  status      Status   @default(PENDING)
  createdAt   DateTime @default(now())
  updatedAt   DateTime @updatedAt
}

model Message {
  id        String   @id @default(cuid())
  userId    String
  user      User     @relation(fields: [userId], references: [id])
  content   String
  isFromAdmin Boolean @default(false)
  createdAt DateTime @default(now())
}

enum Role {
  CLIENT
  ADMIN
}

enum Status {
  PENDING
  CONFIRMED
  COMPLETED
  CANCELLED
}
EOF

# 8. src/lib/prisma.ts
cat > src/lib/prisma.ts << 'EOF'
import { PrismaClient } from '@prisma/client'

const globalForPrisma = globalThis as unknown as {
  prisma: PrismaClient | undefined
}

export const prisma = globalForPrisma.prisma ?? new PrismaClient()

if (process.env.NODE_ENV !== 'production') globalForPrisma.prisma = prisma
EOF

# 9. src/lib/auth.ts
cat > src/lib/auth.ts << 'EOF'
import { NextAuthOptions } from "next-auth";
import CredentialsProvider from "next-auth/providers/credentials";
import { PrismaAdapter } from "@next-auth/prisma-adapter";
import bcrypt from "bcryptjs";
import { prisma } from "./prisma";

export const authOptions: NextAuthOptions = {
  adapter: PrismaAdapter(prisma),
  session: { strategy: "jwt" },
  providers: [
    CredentialsProvider({
      name: "credentials",
      credentials: {
        email: { label: "Email", type: "email" },
        password: { label: "Password", type: "password" }
      },
      async authorize(credentials) {
        if (!credentials?.email || !credentials?.password) return null;

        const user = await prisma.user.findUnique({
          where: { email: credentials.email }
        });

        if (!user || !user.password) return null;

        const isValid = await bcrypt.compare(credentials.password, user.password);
        if (!isValid) return null;

        return { id: user.id, email: user.email, name: user.name, role: user.role };
      }
    })
  ],
  callbacks: {
    async jwt({ token, user }) {
      if (user) {
        token.id = user.id;
        token.role = user.role;
      }
      return token;
    },
    async session({ session, token }) {
      if (session?.user) {
        session.user.id = token.id as string;
        session.user.role = token.role as string;
      }
      return session;
    }
  },
  pages: {
    signIn: "/login",
  },
  secret: process.env.NEXTAUTH_SECRET,
};
EOF

# 10. src/pages/api/auth/[...nextauth].ts
mkdir -p src/pages/api/auth
cat > src/pages/api/auth/[...nextauth].ts << 'EOF'
import NextAuth from "next-auth";
import { authOptions } from "../../../lib/auth";

export default NextAuth(authOptions);
EOF

# 11. src/pages/api/auth/register.ts
cat > src/pages/api/auth/register.ts << 'EOF'
import { NextApiRequest, NextApiResponse } from "next";
import bcrypt from "bcryptjs";
import { prisma } from "../../../lib/prisma";

export default async function handler(req: NextApiRequest, res: NextApiResponse) {
  if (req.method !== "POST") return res.status(405).end();

  const { email, password, name } = req.body;
  if (!email || !password) return res.status(400).json({ error: "Missing fields" });

  const existing = await prisma.user.findUnique({ where: { email } });
  if (existing) return res.status(409).json({ error: "Email already registered" });

  const hashed = await bcrypt.hash(password, 10);
  const user = await prisma.user.create({
    data: { email, password: hashed, name, role: "CLIENT" }
  });

  res.status(201).json({ id: user.id, email: user.email });
}
EOF

# 12. src/pages/api/messages/index.ts
mkdir -p src/pages/api/messages
cat > src/pages/api/messages/index.ts << 'EOF'
import { NextApiRequest, NextApiResponse } from "next";
import { getServerSession } from "next-auth";
import { authOptions } from "../../../lib/auth";
import { prisma } from "../../../lib/prisma";

export default async function handler(req: NextApiRequest, res: NextApiResponse) {
  const session = await getServerSession(req, res, authOptions);
  if (!session) return res.status(401).json({ error: "Unauthorized" });

  const userId = session.user.id;

  if (req.method === "GET") {
    const messages = await prisma.message.findMany({
      where: { userId },
      orderBy: { createdAt: "asc" }
    });
    return res.json(messages);
  }

  if (req.method === "POST") {
    const { content } = req.body;
    if (!content) return res.status(400).json({ error: "Content required" });

    const message = await prisma.message.create({
      data: {
        userId,
        content,
        isFromAdmin: false
      }
    });
    return res.status(201).json(message);
  }

  res.status(405).end();
}
EOF

# 13. src/pages/api/messages/admin.ts
cat > src/pages/api/messages/admin.ts << 'EOF'
import { NextApiRequest, NextApiResponse } from "next";
import { getServerSession } from "next-auth";
import { authOptions } from "../../../lib/auth";
import { prisma } from "../../../lib/prisma";

export default async function handler(req: NextApiRequest, res: NextApiResponse) {
  const session = await getServerSession(req, res, authOptions);
  if (!session || session.user.role !== "ADMIN") return res.status(403).json({ error: "Forbidden" });

  if (req.method === "GET") {
    const messages = await prisma.message.findMany({
      include: { user: { select: { email: true, name: true } } },
      orderBy: { createdAt: "desc" }
    });
    return res.json(messages);
  }

  if (req.method === "POST") {
    const { userId, content } = req.body;
    if (!userId || !content) return res.status(400).json({ error: "Missing fields" });

    const message = await prisma.message.create({
      data: {
        userId,
        content,
        isFromAdmin: true
      }
    });
    return res.status(201).json(message);
  }

  res.status(405).end();
}
EOF

# 14. src/pages/api/services/index.ts
mkdir -p src/pages/api/services
cat > src/pages/api/services/index.ts << 'EOF'
import { NextApiRequest, NextApiResponse } from "next";
import { getServerSession } from "next-auth";
import { authOptions } from "../../../lib/auth";
import { prisma } from "../../../lib/prisma";

export default async function handler(req: NextApiRequest, res: NextApiResponse) {
  const session = await getServerSession(req, res, authOptions);
  if (!session) return res.status(401).json({ error: "Unauthorized" });

  if (req.method === "POST") {
    const { serviceType, date, address, notes } = req.body;
    if (!serviceType || !address) return res.status(400).json({ error: "Missing fields" });

    const request = await prisma.serviceRequest.create({
      data: {
        userId: session.user.id,
        serviceType,
        date: date ? new Date(date) : null,
        address,
        notes,
      }
    });
    return res.status(201).json(request);
  }

  if (req.method === "GET") {
    const requests = await prisma.serviceRequest.findMany({
      where: { userId: session.user.id },
      orderBy: { createdAt: "desc" }
    });
    return res.json(requests);
  }

  res.status(405).end();
}
EOF

# 15. src/pages/api/contact.ts
cat > src/pages/api/contact.ts << 'EOF'
import { NextApiRequest, NextApiResponse } from "next";

export default async function handler(req: NextApiRequest, res: NextApiResponse) {
  if (req.method !== "POST") return res.status(405).end();

  const { name, email, phone, message } = req.body;
  if (!name || !email || !message) return res.status(400).json({ error: "Missing fields" });

  // Ici tu peux ajouter l'envoi d'email ou l'enregistrement en base
  // Pour l'exemple, on répond juste OK

  res.status(200).json({ success: true });
}
EOF

# 16. src/types/next-auth.d.ts
mkdir -p src/types
cat > src/types/next-auth.d.ts << 'EOF'
import "next-auth";

declare module "next-auth" {
  interface User {
    id: string;
    role: string;
  }
  interface Session {
    user: User & {
      id: string;
      role: string;
    };
  }
}
EOF

# 17. src/styles/globals.css
mkdir -p src/styles
cat > src/styles/globals.css << 'EOF'
@tailwind base;
@tailwind components;
@tailwind utilities;
EOF

# 18. src/pages/_app.tsx
mkdir -p src/pages
cat > src/pages/_app.tsx << 'EOF'
import '@/styles/globals.css'
import type { AppProps } from 'next/app'
import { SessionProvider } from "next-auth/react"

export default function App({ Component, pageProps: { session, ...pageProps } }: AppProps) {
  return (
    <SessionProvider session={session}>
      <Component {...pageProps} />
    </SessionProvider>
  )
}
EOF

# 19. src/pages/_document.tsx
cat > src/pages/_document.tsx << 'EOF'
import { Html, Head, Main, NextScript } from 'next/document'

export default function Document() {
  return (
    <Html lang="pt-BR">
      <Head />
      <body>
        <Main />
        <NextScript />
      </body>
    </Html>
  )
}
EOF

# 20. src/components/layout/Layout.tsx
mkdir -p src/components/layout
cat > src/components/layout/Layout.tsx << 'EOF'
import React from 'react'
import Header from './Header'
import Footer from './Footer'

export default function Layout({ children }: { children: React.ReactNode }) {
  return (
    <div className="flex flex-col min-h-screen">
      <Header />
      <main className="flex-grow">{children}</main>
      <Footer />
    </div>
  )
}
EOF

# 21. src/components/layout/Header.tsx
cat > src/components/layout/Header.tsx << 'EOF'
import Link from 'next/link'
import { useSession, signOut } from 'next-auth/react'

export default function Header() {
  const { data: session } = useSession()

  return (
    <header className="bg-blue-600 text-white shadow-md">
      <nav className="container mx-auto px-4 py-4 flex justify-between items-center">
        <Link href="/" className="text-2xl font-bold">Limpeza SP</Link>
        <div className="space-x-4">
          <Link href="/services/limpeza-residencial">Residencial</Link>
          <Link href="/services/limpeza-comercial">Comercial</Link>
          {session ? (
            <>
              <Link href="/dashboard">Dashboard</Link>
              {session.user.role === 'ADMIN' && <Link href="/admin">Admin</Link>}
              <button onClick={() => signOut()} className="bg-red-500 px-3 py-1 rounded">Sair</button>
            </>
          ) : (
            <>
              <Link href="/login">Login</Link>
              <Link href="/register">Cadastro</Link>
            </>
          )}
        </div>
      </nav>
    </header>
  )
}
EOF

# 22. src/components/layout/Footer.tsx
cat > src/components/layout/Footer.tsx << 'EOF'
export default function Footer() {
  return (
    <footer className="bg-gray-800 text-white py-6">
      <div className="container mx-auto px-4 text-center">
        <p>&copy; {new Date().getFullYear()} Limpeza SP. Todos os direitos reservados.</p>
        <p className="mt-2">Telefone: <a href="tel:+5511999999999" className="underline">(11) 99999-9999</a></p>
      </div>
    </footer>
  )
}
EOF

# 23. src/components/home/Hero.tsx
mkdir -p src/components/home
cat > src/components/home/Hero.tsx << 'EOF'
import Link from 'next/link'

export default function Hero() {
  return (
    <section className="bg-gradient-to-r from-blue-500 to-blue-700 text-white py-20">
      <div className="container mx-auto px-4 text-center">
        <h1 className="text-4xl md:text-5xl font-bold mb-4">Serviços de Limpeza Profissionais em São Paulo</h1>
        <p className="text-xl mb-8">Residencial, comercial e pós-obra. Atendimento rápido e de confiança.</p>
        <div className="space-x-4">
          <Link href="/register" className="bg-white text-blue-600 px-6 py-3 rounded-lg font-semibold hover:bg-gray-100">Solicitar orçamento</Link>
          <a href="tel:+5511999999999" className="bg-green-600 text-white px-6 py-3 rounded-lg font-semibold hover:bg-green-700 inline-block">Ligue agora</a>
        </div>
      </div>
    </section>
  )
}
EOF

# 24. src/components/home/Services.tsx
cat > src/components/home/Services.tsx << 'EOF'
import Link from 'next/link'

const services = [
  { title: 'Limpeza Residencial', description: 'Apartamentos e casas com excelência.', slug: 'limpeza-residencial' },
  { title: 'Limpeza Comercial', description: 'Escritórios e comércios em geral.', slug: 'limpeza-comercial' },
  { title: 'Pós-obra', description: 'Limpeza pesada após reformas.', slug: 'pos-obra' },
]

export default function Services() {
  return (
    <section className="py-16 bg-gray-50">
      <div className="container mx-auto px-4">
        <h2 className="text-3xl font-bold text-center mb-12">Nossos Serviços</h2>
        <div className="grid md:grid-cols-3 gap-8">
          {services.map((s) => (
            <div key={s.slug} className="bg-white p-6 rounded-lg shadow-md">
              <h3 className="text-xl font-semibold mb-2">{s.title}</h3>
              <p className="text-gray-600 mb-4">{s.description}</p>
              <Link href={`/services/${s.slug}`} className="text-blue-600 hover:underline">Saiba mais →</Link>
            </div>
          ))}
        </div>
      </div>
    </section>
  )
}
EOF

# 25. src/components/home/About.tsx
cat > src/components/home/About.tsx << 'EOF'
export default function About() {
  return (
    <section className="py-16">
      <div className="container mx-auto px-4">
        <h2 className="text-3xl font-bold text-center mb-8">Sobre Nós</h2>
        <div className="max-w-3xl mx-auto text-center">
          <p className="text-lg text-gray-700">
            Somos uma microempresa familiar dedicada a oferecer serviços de limpeza de alta qualidade em São Paulo.
            Com mais de 10 anos de experiência, garantimos satisfação e confiança em cada atendimento.
          </p>
        </div>
      </div>
    </section>
  )
}
EOF

# 26. src/components/home/ContactForm.tsx
cat > src/components/home/ContactForm.tsx << 'EOF'
import { useState } from 'react'

export default function ContactForm() {
  const [formData, setFormData] = useState({ name: '', email: '', phone: '', message: '' })
  const [status, setStatus] = useState('')

  const handleChange = (e: React.ChangeEvent<HTMLInputElement | HTMLTextAreaElement>) => {
    setFormData({ ...formData, [e.target.name]: e.target.value })
  }

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()
    setStatus('Enviando...')
    try {
      const res = await fetch('/api/contact', {
        method: 'POST',
        headers: { 'Content-Type': 'application/json' },
        body: JSON.stringify(formData)
      })
      if (res.ok) {
        setStatus('Mensagem enviada com sucesso!')
        setFormData({ name: '', email: '', phone: '', message: '' })
      } else {
        setStatus('Erro ao enviar. Tente novamente.')
      }
    } catch {
      setStatus('Erro ao enviar. Tente novamente.')
    }
  }

  return (
    <section className="py-16 bg-gray-100">
      <div className="container mx-auto px-4 max-w-2xl">
        <h2 className="text-3xl font-bold text-center mb-8">Entre em contato</h2>
        <form onSubmit={handleSubmit} className="space-y-4">
          <input type="text" name="name" placeholder="Seu nome" value={formData.name} onChange={handleChange} required className="w-full p-3 border rounded" />
          <input type="email" name="email" placeholder="Seu e-mail" value={formData.email} onChange={handleChange} required className="w-full p-3 border rounded" />
          <input type="tel" name="phone" placeholder="Telefone" value={formData.phone} onChange={handleChange} className="w-full p-3 border rounded" />
          <textarea name="message" placeholder="Mensagem" value={formData.message} onChange={handleChange} required rows={4} className="w-full p-3 border rounded"></textarea>
          <button type="submit" className="w-full bg-blue-600 text-white p-3 rounded hover:bg-blue-700">Enviar</button>
          {status && <p className="text-center">{status}</p>}
        </form>
      </div>
    </section>
  )
}
EOF

# 27. src/pages/index.tsx
cat > src/pages/index.tsx << 'EOF'
import Head from 'next/head'
import Hero from '../components/home/Hero'
import Services from '../components/home/Services'
import About from '../components/home/About'
import ContactForm from '../components/home/ContactForm'
import Layout from '../components/layout/Layout'

export default function Home() {
  return (
    <Layout>
      <Head>
        <title>Limpeza SP - Serviços de Limpeza em São Paulo</title>
        <meta name="description" content="Serviços profissionais de limpeza residencial e comercial em São Paulo. Solicite um orçamento online." />
        <meta name="keywords" content="limpeza, serviço de limpeza, limpeza em São Paulo, diarista, faxina" />
        <meta property="og:title" content="Limpeza SP - Serviços de Limpeza" />
        <meta property="og:description" content="Limpeza profissional em São Paulo. Agende já!" />
        <meta property="og:image" content="/images/og-image.jpg" />
        <script
          type="application/ld+json"
          dangerouslySetInnerHTML={{
            __html: JSON.stringify({
              "@context": "https://schema.org",
              "@type": "LocalBusiness",
              "name": "Limpeza SP",
              "image": "https://www.limp ezasp.com/images/logo.png",
              "address": {
                "@type": "PostalAddress",
                "addressLocality": "São Paulo",
                "addressRegion": "SP",
                "addressCountry": "BR"
              },
              "telephone": "+5511999999999",
              "priceRange": "$$",
              "areaServed": "São Paulo, SP"
            })
          }}
        />
      </Head>
      <Hero />
      <Services />
      <About />
      <ContactForm />
    </Layout>
  )
}
EOF

# 28. src/pages/services/[slug].tsx
mkdir -p src/pages/services
cat > src/pages/services/[slug].tsx << 'EOF'
import { GetStaticProps, GetStaticPaths } from "next";
import Head from "next/head";
import Layout from "../../components/layout/Layout";

const services = [
  { slug: "limpeza-residencial", name: "Limpeza Residencial", description: "Limpeza completa para apartamentos e casas em São Paulo.", content: "Detalhes sobre limpeza residencial..." },
  { slug: "limpeza-comercial", name: "Limpeza Comercial", description: "Escritórios e comércios com limpeza profissional.", content: "Detalhes sobre limpeza comercial..." },
  { slug: "pos-obra", name: "Limpeza Pós-Obra", description: "Limpeza pesada após reformas e construções.", content: "Detalhes sobre limpeza pós-obra..." },
];

export default function ServicePage({ service }: { service: typeof services[0] }) {
  return (
    <Layout>
      <Head>
        <title>{service.name} em São Paulo | Limpeza SP</title>
        <meta name="description" content={service.description} />
      </Head>
      <div className="container mx-auto px-4 py-12">
        <h1 className="text-3xl font-bold mb-4">{service.name}</h1>
        <p className="text-lg mb-6">{service.description}</p>
        <div className="prose max-w-none">
          <p>{service.content}</p>
        </div>
        <div className="mt-8">
          <a href="tel:+5511999999999" className="bg-green-600 text-white px-6 py-3 rounded-lg inline-block">Ligue para agendar</a>
        </div>
      </div>
    </Layout>
  );
}

export const getStaticPaths: GetStaticPaths = async () => {
  const paths = services.map((s) => ({ params: { slug: s.slug } }));
  return { paths, fallback: false };
};

export const getStaticProps: GetStaticProps = async ({ params }) => {
  const service = services.find((s) => s.slug === params?.slug);
  return { props: { service } };
};
EOF

# 29. src/pages/login.tsx
cat > src/pages/login.tsx << 'EOF'
import { useState } from 'react'
import { signIn } from 'next-auth/react'
import { useRouter } from 'next/router'
import Link from 'next/link'
import Layout from '../components/layout/Layout'

export default function Login() {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [error, setError] = useState('')
  const router = useRouter()

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()
    const result = await signIn('credentials', {
      redirect: false,
      email,
      password,
    })
    if (result?.error) {
      setError('Email ou senha inválidos')
    } else {
      router.push('/dashboard')
    }
  }

  return (
    <Layout>
      <div className="max-w-md mx-auto mt-10 p-6 bg-white rounded shadow">
        <h1 className="text-2xl font-bold mb-6">Login</h1>
        {error && <p className="text-red-600 mb-4">{error}</p>}
        <form onSubmit={handleSubmit} className="space-y-4">
          <input type="email" placeholder="Email" value={email} onChange={(e) => setEmail(e.target.value)} required className="w-full p-2 border rounded" />
          <input type="password" placeholder="Senha" value={password} onChange={(e) => setPassword(e.target.value)} required className="w-full p-2 border rounded" />
          <button type="submit" className="w-full bg-blue-600 text-white p-2 rounded hover:bg-blue-700">Entrar</button>
        </form>
        <p className="mt-4 text-center">
          Não tem conta? <Link href="/register" className="text-blue-600 hover:underline">Cadastre-se</Link>
        </p>
      </div>
    </Layout>
  )
}
EOF

# 30. src/pages/register.tsx
cat > src/pages/register.tsx << 'EOF'
import { useState } from 'react'
import { useRouter } from 'next/router'
import Link from 'next/link'
import Layout from '../components/layout/Layout'

export default function Register() {
  const [email, setEmail] = useState('')
  const [password, setPassword] = useState('')
  const [name, setName] = useState('')
  const [error, setError] = useState('')
  const [success, setSuccess] = useState(false)
  const router = useRouter()

  const handleSubmit = async (e: React.FormEvent) => {
    e.preventDefault()
    const res = await fetch('/api/auth/register', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ email, password, name })
    })
    if (res.ok) {
      setSuccess(true)
      setTimeout(() => router.push('/login'), 2000)
    } else {
      const data = await res.json()
      setError(data.error || 'Erro ao cadastrar')
    }
  }

  return (
    <Layout>
      <div className="max-w-md mx-auto mt-10 p-6 bg-white rounded shadow">
        <h1 className="text-2xl font-bold mb-6">Cadastro</h1>
        {error && <p className="text-red-600 mb-4">{error}</p>}
        {success && <p className="text-green-600 mb-4">Cadastro realizado! Redirecionando...</p>}
        <form onSubmit={handleSubmit} className="space-y-4">
          <input type="text" placeholder="Nome" value={name} onChange={(e) => setName(e.target.value)} className="w-full p-2 border rounded" />
          <input type="email" placeholder="Email" value={email} onChange={(e) => setEmail(e.target.value)} required className="w-full p-2 border rounded" />
          <input type="password" placeholder="Senha" value={password} onChange={(e) => setPassword(e.target.value)} required className="w-full p-2 border rounded" />
          <button type="submit" className="w-full bg-blue-600 text-white p-2 rounded hover:bg-blue-700">Cadastrar</button>
        </form>
        <p className="mt-4 text-center">
          Já tem conta? <Link href="/login" className="text-blue-600 hover:underline">Faça login</Link>
        </p>
      </div>
    </Layout>
  )
}
EOF

# 31. src/pages/dashboard.tsx
cat > src/pages/dashboard.tsx << 'EOF'
import { useSession, getSession } from 'next-auth/react'
import { GetServerSideProps } from 'next'
import Layout from '../components/layout/Layout'
import ChatInterface from '../components/chat/ChatInterface'
import { useState, useEffect } from 'react'

export default function Dashboard() {
  const { data: session } = useSession()
  const [requests, setRequests] = useState([])

  useEffect(() => {
    fetch('/api/services')
      .then(res => res.json())
      .then(setRequests)
  }, [])

  if (!session) return <Layout><p>Você precisa estar logado.</p></Layout>

  return (
    <Layout>
      <div className="container mx-auto px-4 py-8">
        <h1 className="text-3xl font-bold mb-6">Olá, {session.user.name || session.user.email}</h1>
        <div className="grid md:grid-cols-2 gap-8">
          <div>
            <h2 className="text-2xl font-semibold mb-4">Minhas solicitações</h2>
            {requests.length === 0 ? (
              <p>Você ainda não fez nenhuma solicitação.</p>
            ) : (
              <ul className="space-y-2">
                {requests.map((req: any) => (
                  <li key={req.id} className="border p-4 rounded">
                    <p><strong>Serviço:</strong> {req.serviceType}</p>
                    <p><strong>Data:</strong> {req.date ? new Date(req.date).toLocaleDateString() : 'Não agendado'}</p>
                    <p><strong>Status:</strong> {req.status}</p>
                  </li>
                ))}
              </ul>
            )}
            <button className="mt-4 bg-blue-600 text-white px-4 py-2 rounded" onClick={() => window.location.href = '/#contact'}>
              Solicitar novo serviço
            </button>
          </div>
          <div>
            <h2 className="text-2xl font-semibold mb-4">Chat com o proprietário</h2>
            <ChatInterface />
          </div>
        </div>
      </div>
    </Layout>
  )
}

export const getServerSideProps: GetServerSideProps = async (context) => {
  const session = await getSession(context)
  if (!session) {
    return {
      redirect: { destination: '/login', permanent: false }
    }
  }
  return { props: { session } }
}
EOF

# 32. src/components/chat/ChatInterface.tsx
mkdir -p src/components/chat
cat > src/components/chat/ChatInterface.tsx << 'EOF'
import { useEffect, useState } from "react";
import { useSession } from "next-auth/react";

export default function ChatInterface() {
  const { data: session } = useSession();
  const [messages, setMessages] = useState<any[]>([]);
  const [newMessage, setNewMessage] = useState("");

  const fetchMessages = async () => {
    const res = await fetch("/api/messages");
    const data = await res.json();
    setMessages(data);
  };

  useEffect(() => {
    fetchMessages();
    const interval = setInterval(fetchMessages, 5000);
    return () => clearInterval(interval);
  }, []);

  const sendMessage = async (e: React.FormEvent) => {
    e.preventDefault();
    if (!newMessage.trim()) return;
    await fetch("/api/messages", {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ content: newMessage })
    });
    setNewMessage("");
    fetchMessages();
  };

  return (
    <div className="border rounded-lg p-4 h-96 flex flex-col">
      <div className="flex-1 overflow-y-auto mb-4">
        {messages.map((msg) => (
          <div key={msg.id} className={`mb-2 ${msg.isFromAdmin ? "text-blue-600" : "text-gray-800"}`}>
            <span className="font-semibold">{msg.isFromAdmin ? "Proprietário" : "Você"}:</span> {msg.content}
          </div>
        ))}
      </div>
      <form onSubmit={sendMessage} className="flex gap-2">
        <input
          type="text"
          value={newMessage}
          onChange={(e) => setNewMessage(e.target.value)}
          className="flex-1 border rounded px-3 py-2"
          placeholder="Digite sua mensagem..."
        />
        <button type="submit" className="bg-blue-600 text-white px-4 py-2 rounded">Enviar</button>
      </form>
    </div>
  );
}
EOF

# 33. src/pages/admin/index.tsx
mkdir -p src/pages/admin
cat > src/pages/admin/index.tsx << 'EOF'
import { getSession } from 'next-auth/react'
import { GetServerSideProps } from 'next'
import Layout from '../../components/layout/Layout'
import Link from 'next/link'

export default function AdminDashboard() {
  return (
    <Layout>
      <div className="container mx-auto px-4 py-8">
        <h1 className="text-3xl font-bold mb-6">Painel do Administrador</h1>
        <div className="grid md:grid-cols-2 gap-6">
          <Link href="/admin/messages" className="block p-6 bg-white rounded-lg shadow hover:shadow-lg">
            <h2 className="text-xl font-semibold">Mensagens dos clientes</h2>
            <p className="text-gray-600">Visualize e responda às mensagens.</p>
          </Link>
          <Link href="/admin/requests" className="block p-6 bg-white rounded-lg shadow hover:shadow-lg">
            <h2 className="text-xl font-semibold">Solicitações de serviço</h2>
            <p className="text-gray-600">Gerencie as solicitações.</p>
          </Link>
        </div>
      </div>
    </Layout>
  )
}

export const getServerSideProps: GetServerSideProps = async (context) => {
  const session = await getSession(context)
  if (!session || session.user.role !== 'ADMIN') {
    return {
      redirect: { destination: '/', permanent: false }
    }
  }
  return { props: { session } }
}
EOF

# 34. src/pages/admin/messages.tsx
cat > src/pages/admin/messages.tsx << 'EOF'
import { useState, useEffect } from 'react'
import { getSession } from 'next-auth/react'
import { GetServerSideProps } from 'next'
import Layout from '../../components/layout/Layout'

export default function AdminMessages() {
  const [messages, setMessages] = useState<any[]>([])
  const [replyContent, setReplyContent] = useState('')
  const [selectedUserId, setSelectedUserId] = useState('')

  useEffect(() => {
    fetch('/api/messages/admin')
      .then(res => res.json())
      .then(setMessages)
  }, [])

  const sendReply = async (e: React.FormEvent) => {
    e.preventDefault()
    if (!replyContent.trim() || !selectedUserId) return
    await fetch('/api/messages/admin', {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ userId: selectedUserId, content: replyContent })
    })
    setReplyContent('')
    const res = await fetch('/api/messages/admin')
    const data = await res.json()
    setMessages(data)
  }

  const messagesByUser = messages.reduce((acc, msg) => {
    if (!acc[msg.userId]) acc[msg.userId] = { user: msg.user, messages: [] }
    acc[msg.userId].messages.push(msg)
    return acc
  }, {} as Record<string, { user: any, messages: any[] }>)

  return (
    <Layout>
      <div className="container mx-auto px-4 py-8">
        <h1 className="text-3xl font-bold mb-6">Messages des clients</h1>
        <div className="grid md:grid-cols-3 gap-6">
          <div className="col-span-1 border-r pr-4">
            <h2 className="text-xl font-semibold mb-4">Clients</h2>
            <ul>
              {Object.values(messagesByUser).map(({ user }) => (
                <li key={user.id} className="mb-2">
                  <button
                    onClick={() => setSelectedUserId(user.id)}
                    className={`text-left w-full p-2 rounded ${selectedUserId === user.id ? 'bg-blue-100' : 'hover:bg-gray-100'}`}
                  >
                    {user.name || user.email}
                  </button>
                </li>
              ))}
            </ul>
          </div>
          <div className="col-span-2">
            {selectedUserId ? (
              <div>
                <h2 className="text-xl font-semibold mb-4">Conversa</h2>
                <div className="border rounded-lg p-4 h-96 overflow-y-auto mb-4">
                  {messagesByUser[selectedUserId]?.messages.map((msg) => (
                    <div key={msg.id} className={`mb-2 ${msg.isFromAdmin ? 'text-blue-600 text-right' : 'text-gray-800'}`}>
                      <span className="font-semibold">{msg.isFromAdmin ? 'Você' : 'Cliente'}:</span> {msg.content}
                    </div>
                  ))}
                </div>
                <form onSubmit={sendReply} className="flex gap-2">
                  <input
                    type="text"
                    value={replyContent}
                    onChange={(e) => setReplyContent(e.target.value)}
                    className="flex-1 border rounded px-3 py-2"
                    placeholder="Sua resposta..."
                  />
                  <button type="submit" className="bg-blue-600 text-white px-4 py-2 rounded">Enviar</button>
                </form>
              </div>
            ) : (
              <p className="text-gray-500">Sélectionnez un client pour voir les messages.</p>
            )}
          </div>
        </div>
      </div>
    </Layout>
  )
}

export const getServerSideProps: GetServerSideProps = async (context) => {
  const session = await getSession(context)
  if (!session || session.user.role !== 'ADMIN') {
    return {
      redirect: { destination: '/', permanent: false }
    }
  }
  return { props: { session } }
}
EOF

# 35. next-sitemap.config.js
cat > next-sitemap.config.js << 'EOF'
/** @type {import('next-sitemap').IConfig} */
module.exports = {
  siteUrl: process.env.SITE_URL || 'https://www.limp ezasp.com',
  generateRobotsTxt: true,
  robotsTxtOptions: {
    policies: [
      { userAgent: '*', allow: '/' },
    ],
  },
}
EOF

# 36. README.md
cat > README.md << 'EOF'
# Limpeza SP - Site para service de nettoyage à São Paulo

## Prérequis
- Node.js 18+
- PostgreSQL (local ou service comme Supabase)

## Installation

1. Clonez ce dépôt ou copiez les fichiers dans un dossier.
2. Installez les dépendances :
   ```bash
   npm install