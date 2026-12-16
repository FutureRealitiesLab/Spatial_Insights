function [typeHeader, payload] = siN3m(V, F, objId, N)
%SIN3M Formen vieler Objekte in einem Frame (Magic N3m<k>), z. B. Neuronen oder Gebaeude.
%   [th, pl] = siN3m(V, F, objId, N)
%   V      [nv x 3] Eckpunkte in Metern, absolut in der Spatial Box (x, y, z mit z oben)
%   F      [nf x 3] Dreiecke, Indizes in V (1-basiert wie bei patch), gegen den Uhrzeigersinn
%          von aussen gesehen (sonst sieht man die Innenseite)
%   objId  [nv x 1] Objektnummer je Eckpunkt, 1..N (welches Objekt diese Ecke gehoert)
%   N      Anzahl der Objekte (= Spalten von N3a)
%   Normalen werden hier aus den Dreiecken berechnet. Typische Quellen: isosurface, stlread,
%   patch-Daten, alphaShape; mehrere Objekte einfach untereinander haengen (F verschieben).
    V = double(V); F = double(F);
    nv = size(V, 1); nf = size(F, 1);
    % Eckpunkt-Normalen: Flaechennormalen (nach Flaeche gewichtet) je Ecke aufsummieren
    fn = cross(V(F(:, 2), :) - V(F(:, 1), :), V(F(:, 3), :) - V(F(:, 1), :), 2);
    vn = zeros(nv, 3);
    for c = 1:3
        vn(:, c) = accumarray(F(:), repmat(fn(:, c), 3, 1), [nv, 1]);
    end
    len = sqrt(sum(vn .^ 2, 2)); len(len == 0) = 1;
    vn = vn ./ len;
    nrm = int8(round(max(min(vn, 1), -1) * 127));
    nrm = [nrm, zeros(nv, 1, 'int8')];
    typeHeader = typecast(uint32([nv, nf, N]), 'uint8');
    payload = [typecast(single(reshape(V.', 1, [])), 'uint8'), ...
               typecast(reshape(nrm.', 1, []), 'uint8'), ...
               typecast(single(objId(:).' - 1), 'uint8'), ...
               typecast(uint32(reshape(F.' - 1, 1, [])), 'uint8')];
end
