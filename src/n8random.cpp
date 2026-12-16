// System-Zufall für n8proto und TweetNaCl
#include "n8proto.h"
#include <string.h>

#ifdef __SYMBIAN32__
#include <e32std.h>
#include <random.h>      // TRandom, LIBRARY random.lib

bool n8m::randomBytes(u8 *out, unsigned long n)
{
    TPtr8 ptr(out, (TInt)n, (TInt)n);
    TRAPD(err, TRandom::RandomL(ptr));
    if (err != KErrNone || ptr.Length() != (TInt)n) {
        memset(out, 0, n);
        return false;
    }
    return true;
}
#else
#include <stdio.h>

bool n8m::randomBytes(u8 *out, unsigned long n)
{
    FILE *f = fopen("/dev/urandom", "rb");
    if (!f) return false;
    size_t r = fread(out, 1, n, f);
    fclose(f);
    return r == n;
}
#endif

// TweetNaCl braucht das Symbol (nur für *_keypair, die wir nicht benutzen)
extern "C" void randombytes(unsigned char *p, unsigned long long n)
{
    if (!n8m::randomBytes(p, (unsigned long)n))
        memset(p, 0, (size_t)n);
}
