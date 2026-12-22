export default function AccountingPage() {
  return (
    <main className="p-4 max-w-3xl mx-auto">
      <h1 className="text-xl font-bold">Comptabilité</h1>
      <ul className="mt-2 text-sm space-y-1">
        <li><a className="underline" href="/cash/journal">Journal</a></li>
        <li><a className="underline" href="/cash/sessions">Sessions</a></li>
        <li>Dépenses : POST /api/accounting/expenses</li>
        <li>Fournisseurs : POST /api/accounting/supplier-payments</li>
      </ul>
    </main>
  );
}
