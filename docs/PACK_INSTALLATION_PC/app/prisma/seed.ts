import { PrismaClient } from '@prisma/client';

const prisma = new PrismaClient();

async function main() {
  const store = await prisma.store.upsert({
    where: { id: 'demo-store' },
    create: {
      id: 'demo-store',
      name: 'Épicerie Démo',
      currencyCode: 'MGA',
      locale: 'fr',
      timezone: 'Indian/Antananarivo',
      createdAtUtc: new Date(),
      updatedAtUtc: new Date(),
    },
    update: {},
  });
  const cat = await prisma.category.upsert({
    where: { id: 'demo-cat' },
    create: { id: 'demo-cat', storeId: store.id, name: 'Épicerie', createdAtUtc: new Date() },
    update: {},
  });
  await prisma.product.upsert({
    where: { storeId_internalCode: { storeId: store.id, internalCode: 'RIZ-1KG' } },
    create: {
      id: 'demo-riz',
      storeId: store.id,
      categoryId: cat.id,
      internalCode: 'RIZ-1KG',
      name: 'Riz 1kg',
      unit: 'kg',
      quantityScale: 1000,
      salePriceMinor: 5000,
      createdAtUtc: new Date(),
      updatedAtUtc: new Date(),
    },
    update: {},
  });
  console.log('seed ok', store.id);
}

main().finally(() => prisma.$disconnect());
