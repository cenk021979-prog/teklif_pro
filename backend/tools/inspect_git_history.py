import subprocess

commits = ["9053848", "967e25c", "f25c385", "ee5d0b8", "HEAD"]
for c in commits:
    try:
        out = subprocess.run(["git", "show", f"{c}:lib/screens/home/company_home_screen.dart"], capture_output=True)
        text = out.stdout.decode("utf-8", errors="ignore")
        print(f"=== COMMIT {c} ===")
        header_lines = []
        capture = False
        for line in text.splitlines():
            if "class _LandingHeader" in line:
                capture = True
            if capture:
                header_lines.append(line)
                if "class _HeroSection" in line:
                    break
        print("\n".join(header_lines[:50]))
    except Exception as e:
        print(f"Error {c}: {e}")
