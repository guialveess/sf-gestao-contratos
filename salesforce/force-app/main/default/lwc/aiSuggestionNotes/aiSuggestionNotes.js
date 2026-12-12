import { LightningElement, api } from 'lwc';

const ITEM_SEPARATOR = /\s*[;\n]\s*/;

export default class AiSuggestionNotes extends LightningElement {
    @api notes;

    get items() {
        return (this.notes || '')
            .split(ITEM_SEPARATOR)
            .map((text) => text.replace(/^[-•.\s]+|[.\s]+$/g, ''))
            .filter((text) => text)
            .map((text, index) => ({ key: String(index), text: text.charAt(0).toUpperCase() + text.slice(1) }));
    }

    get countLabel() {
        const count = this.items.length;
        return count === 1 ? '1 ponto' : `${count} pontos`;
    }

    handleDismiss() {
        this.dispatchEvent(new CustomEvent('dismiss'));
    }
}
