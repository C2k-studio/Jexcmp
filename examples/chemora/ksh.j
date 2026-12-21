// ksh.j -- the commands of the seed shell, apart from the machine: they use only `jout`, so the same file is tried on the phone as a normal program
// (test_ksh.jex) and inside the kernel on simucli (kernel.jex).

#import "kmem"

String chemora_version() { return "0.0.1"; }

void banner() {
    jout << "Chemora OS " << chemora_version() << " (seed, machine virt, ARM64)\n";
    jout << "type help\n";
}

void help() {
    jout << "help   this list\n";
    jout << "ver    the version\n";
    jout << "echo   print the words\n";
    jout << "mem    the pages of the kernel (used / free)\n";
    jout << "palloc take one page, print its number\n";
    jout << "pfree  give a page back: pfree N\n";
    jout << "halt   stop the machine\n";
}

// one command line; false = halt
bool run_line(String line) {
    String t = line.trim() + "";
    if t.len == 0 { return true; }
    String[] w = t.split(" ");
    String cmd = w[0] + "";
    if cmd == "help" { help(); return true; }
    if cmd == "ver" { jout << "Chemora OS " << chemora_version() << "\n"; return true; }
    if cmd == "echo" {
        for i in 1..w.len { if i > 1 { jout << " "; } jout << w[i]; }
        jout << "\n";
        return true;
    }
    if cmd == "mem" { kmem_report(); return true; }
    if cmd == "palloc" { int f = kmem_alloc(); if f < 0 { jout << "no free page\n"; } else { jout << "page " << f << "\n"; } return true; }
    if cmd == "pfree" {
        if w.len < 2 { jout << "pfree N\n"; return true; }
        int n = w[1].to_int();
        if kmem_free(n) { jout << "freed " << n << "\n"; } else { jout << "bad page " << n << "\n"; }
        return true;
    }
    if cmd == "halt" { jout << "halting\n"; return false; }
    jout << "chemora: unknown command: " << cmd << "  (help)\n";
    return true;
}

