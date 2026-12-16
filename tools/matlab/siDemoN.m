% siDemoN  Beispiel: drei Wuerfel als Objekte, die nacheinander aufleuchten (Magics N3m, N3a).
% Godot starten (F5, SERVER, oder simulation_scene.tscn mit F6), dann dieses Skript.
% Braucht siPackets, siN3m, siN3a im Pfad. MATLAB 2020b+ (udpport).
address = "127.0.0.1"; port = 4242;
box = [0 8 0 4 0 3];
session = randi(2^32 - 1);
u = udpport;

% Formen: drei Wuerfel (je 8 Ecken, 12 Dreiecke), Kantenlaenge 0,6 m, auf 1 m Hoehe
cv = [0 0 0; 1 0 0; 1 1 0; 0 1 0; 0 0 1; 1 0 1; 1 1 1; 0 1 1] * 0.6;
cf = [1 3 2; 1 4 3; 5 6 7; 5 7 8; 1 2 6; 1 6 5; 2 3 7; 2 7 6; 3 4 8; 3 8 7; 4 1 5; 4 5 8];
V = []; F = []; id = [];
for k = 1:3
    F = [F; cf + size(V, 1)];                       %#ok<AGROW>
    V = [V; cv + [1.5 * k + 1.5, 1.7, 1.0]];         %#ok<AGROW>
    id = [id; k * ones(8, 1)];                       %#ok<AGROW>
end
% Fuer die Brillen: Dreiecke gegen den Uhrzeigersinn von aussen (Normale zeigt nach aussen).
[th, pl] = siN3m(V, F, id, 3);
pk = siPackets('N3m0', session, 1, box, th, pl);
for i = 1:numel(pk), write(u, pk{i}, "uint8", address, port); pause(0.002); end

% Aktivitaet live: jedes Objekt leuchtet nacheinander auf (ein Wert je Objekt und Frame)
for t = 1:600
    a = max(0, sin(t / 20 + (0:2) * 2 * pi / 3));    % [1 x 3], Werte 0..1
    [th, pl] = siN3a(a, 0);
    pk = siPackets('N3a0', session, t, box, th, pl);
    for i = 1:numel(pk), write(u, pk{i}, "uint8", address, port); end
    pause(1 / 30);
end
