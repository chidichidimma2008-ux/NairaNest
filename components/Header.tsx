"use client";
import Link from "next/link";
import { useState } from "react";
import { Menu, X, Home, ShieldCheck } from "lucide-react";
export default function Header(){const [open,setOpen]=useState(false);return <header className="header"><div className="nav wrap"><Link href="/" className="brand"><span className="brand-icon"><Home size={20}/></span><span>NairaNest<small>RENT WITH MORE CONFIDENCE</small></span></Link><nav className={open?"navlinks show":"navlinks"}><Link href="/properties">Find a home</Link><Link href="/locations">Locations</Link><Link href="/verification">How verification works</Link><Link href="/safety">Safety centre</Link><Link href="/dashboard">Dashboard</Link></nav><div className="nav-actions"><Link className="signin" href="/login">Log in</Link><Link className="btn btn-dark nav-cta" href="/register">List a property</Link><button className="menu-toggle" onClick={()=>setOpen(!open)} aria-label="Toggle menu">{open?<X/>:<Menu/>}</button></div></div></header>}
