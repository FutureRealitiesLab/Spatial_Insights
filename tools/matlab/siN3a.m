function [typeHeader, payload] = siN3a(values01, fps)
%SIN3A Aktivitaet je Objekt (Magic N3a<k>): ein Wert 0..1 pro Objekt und Zeitschritt.
%   [th, pl] = siN3a(values01, fps)
%   values01  [T x N] (Zeitreihe, die Brillen spielen sie selbst ab) oder [1 x N] (Live-Wert,
%             jeden Frame neu senden). Werte werden auf 0..1 begrenzt und auf 0..255 gerundet.
%   fps       Zeitschritte pro Sekunde (bei einem Live-Wert egal, z. B. 0)
%   Gehoert zu den Formen N3m<k> mit gleicher Ziffer k: Spalte n faerbt Objekt n.
    [T, N] = size(values01);
    q = uint8(round(min(max(double(values01), 0), 1) * 255));
    typeHeader = [typecast(uint32([T, N]), 'uint8'), typecast(single(fps), 'uint8')];
    payload = reshape(q.', 1, []);   % erst alle Objekte von Schritt 1, dann Schritt 2, ...
end
