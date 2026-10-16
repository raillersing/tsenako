// Port de lib/core/money.dart — montants en int64 unité mineure, jamais de double.
export class Money {
  private constructor(readonly minor: number) {}

  static fromMinor(value: number): Money | null {
    if (!Number.isSafeInteger(value) || value < 0) return null;
    return new Money(value);
  }

  static zero(): Money {
    return new Money(0);
  }

  static fromMajor(major: number, factor: number): Money | null {
    if (!Number.isSafeInteger(major) || major < 0 || factor <= 0) return null;
    const v = major * factor;
    if (!Number.isSafeInteger(v)) return null;
    return new Money(v);
  }

  add(other: Money): Money {
    return new Money(this.minor + other.minor);
  }

  subtract(other: Money): Money {
    return new Money(this.minor - other.minor);
  }

  multiply(qty: number): Money {
    return new Money(this.minor * qty);
  }

  format(currencyCode: string): string {
    const symbol = currencyCode === 'MGA' ? 'Ar' : currencyCode === 'EUR' ? '€' : currencyCode === 'USD' ? '$' : currencyCode;
    return `${symbol} ${new Intl.NumberFormat('fr-FR').format(this.minor)}`;
  }

  static formatMinor(minor: number, currency = 'Ar'): string {
    return `${currency} ${new Intl.NumberFormat('fr-FR').format(minor)}`;
  }
}
