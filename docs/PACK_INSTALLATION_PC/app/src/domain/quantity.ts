// Port de lib/core/quantity.dart — quantités scaled, support kg/L sans flottant.
export class Quantity {
  private constructor(readonly scaled: number) {}

  static fromScaled(value: number): Quantity | null {
    if (!Number.isSafeInteger(value) || value <= 0) return null;
    return new Quantity(value);
  }

  static fromDisplay(value: number, scale: number): Quantity | null {
    if (!(value > 0) || !(scale > 0)) return null;
    const scaled = Math.round(value * scale);
    if (!Number.isSafeInteger(scaled) || scaled <= 0) return null;
    return new Quantity(scaled);
  }

  add(other: Quantity): Quantity {
    return new Quantity(this.scaled + other.scaled);
  }

  subtract(other: Quantity): Quantity {
    return new Quantity(this.scaled - other.scaled);
  }

  toDisplay(scale: number): number {
    if (!scale) return 0;
    return this.scaled / scale;
  }

  format(scale: number, fractionDigits = 2): string {
    const display = this.toDisplay(scale);
    if (scale === 1) return display.toFixed(0);
    return display.toFixed(fractionDigits);
  }
}
