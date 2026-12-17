// C++ -> WebAssembly (saf wasm32; Emscripten'den yalnızca malloc/free kütüphanesi alınır).
// Derlemek için: build.ps1

#define WASM_EXPORT(name) extern "C" __attribute__((export_name(name)))

// İki sayıyı toplar.
WASM_EXPORT("add")
double add(double a, double b)
{
    return a + b;
}

// Hız testi: 2..n arasındaki asal sayıları sayar (deneme bölmesi).
// C#, C++ ve JavaScript'te birebir aynı algoritma kullanılır.
WASM_EXPORT("countPrimes")
int countPrimes(int n)
{
    int count = 0;
    for (int i = 2; i <= n; i++)
    {
        bool prime = true;
        for (int d = 2; d * d <= i; d++)
        {
            if (i % d == 0)
            {
                prime = false;
                break;
            }
        }
        if (prime) count++;
    }
    return count;
}

// ===================== İkili ağaçlar: bellek ayırma ve bırakma =====================
// Benchmarks Game'deki binary-trees. Her düğüm ayrı ayrı new ile alınır, delete ile bırakılır.
// new/delete, Emscripten'in varsayılan bellek yöneticisini (dlmalloc) kullanır.

typedef __SIZE_TYPE__ size_t;
extern "C" void* malloc(size_t);
extern "C" void free(void*);
extern "C" unsigned char __heap_base;

// dlmalloc bellek bitince hata kodunu buraya yazar.
extern "C" int* __errno_location() { static int kod; return &kod; }

// dlmalloc belleği buradan ister.
extern "C" void* sbrk(__INTPTR_TYPE__ artis)
{
    static size_t son = 0;
    if (!son) son = ((size_t)&__heap_base + 15) & ~(size_t)15;
    size_t eski = son, yeni = eski + artis, var = __builtin_wasm_memory_size(0) * 65536;
    if (yeni > var && __builtin_wasm_memory_grow(0, (yeni - var + 65535) / 65536) == (size_t)-1)
        return (void*)-1;
    son = yeni;
    return (void*)eski;
}

void* operator new(size_t n)
{
    void* p = malloc(n);
    if (!p) __builtin_trap();
    return p;
}
void operator delete(void* p) noexcept { free(p); }
void operator delete(void* p, size_t) noexcept { free(p); }

struct Node
{
    Node* left;
    Node* right;
};

static Node* buildTree(int depth)
{
    Node* node = new Node;
    if (depth > 0)
    {
        node->left = buildTree(depth - 1);
        node->right = buildTree(depth - 1);
    }
    else
    {
        node->left = nullptr;
        node->right = nullptr;
    }
    return node;
}

// Ağaçtaki düğümleri sayar.
static int checkTree(const Node* node)
{
    return node->left ? 1 + checkTree(node->left) + checkTree(node->right) : 1;
}

static void freeTree(Node* node)
{
    if (node->left)
    {
        freeTree(node->left);
        freeTree(node->right);
    }
    delete node;
}

// Oluşturulan bütün ağaçlardaki toplam düğüm sayısını döndürür.
WASM_EXPORT("binaryTrees")
int binaryTrees(int maxDepth)
{
    Node* tree = buildTree(maxDepth + 1);
    int total = checkTree(tree);
    freeTree(tree);

    Node* longLived = buildTree(maxDepth);
    for (int depth = 4; depth <= maxDepth; depth += 2)
    {
        int count = 1 << (maxDepth - depth + 4);
        for (int i = 1; i <= count; i++)
        {
            tree = buildTree(depth);
            total += checkTree(tree);
            freeTree(tree);
        }
    }
    total += checkTree(longLived);
    freeTree(longLived);
    return total;
}

// ===================== Canvas: Mandelbrot çizimi =====================
// Pikseller WASM belleğindeki bu tampona RGBA olarak yazılır; JS tarafı
// kopyalamadan ImageData olarak canvas'a basar. C# sürümü (Renderer.cs) birebir aynı.

static const int MAX_PIXELS = 1920 * 1080;
static unsigned int pixels[MAX_PIXELS];

WASM_EXPORT("getPixels")
unsigned int* getPixels()
{
    return pixels;
}

// Yinelenme sayısını renge çevirir (sin/cos yok, sadece çarpma). Bellekte R,G,B,A sırası.
static inline unsigned int palette(int k)
{
    double t = (k & 255) / 255.0;
    double u = 1.0 - t;
    int r = (int)(9.0 * u * t * t * t * 255.0);
    int g = (int)(15.0 * u * u * t * t * 255.0);
    int b = (int)(8.5 * u * u * u * t * 255.0);
    return 0xFF000000u | ((unsigned)b << 16) | ((unsigned)g << 8) | (unsigned)r;
}

WASM_EXPORT("renderMandelbrot")
void renderMandelbrot(int width, int height, double centerX, double centerY,
                      double scale, int maxIter, int colorOffset)
{
    if (width * height > MAX_PIXELS) return;

    double halfW = width * 0.5, halfH = height * 0.5;
    for (int y = 0; y < height; y++)
    {
        double ci = centerY + (y - halfH) * scale;
        unsigned int* row = pixels + y * width;
        for (int x = 0; x < width; x++)
        {
            double cr = centerX + (x - halfW) * scale;
            double zr = 0, zi = 0, zr2 = 0, zi2 = 0;
            int i = 0;
            while (i < maxIter && zr2 + zi2 <= 4.0)
            {
                zi = 2.0 * zr * zi + ci;
                zr = zr2 - zi2 + cr;
                zr2 = zr * zr;
                zi2 = zi * zi;
                i++;
            }
            row[x] = (i == maxIter) ? 0xFF000000u : palette(i + colorOffset);
        }
    }
}
