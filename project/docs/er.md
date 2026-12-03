# ER-диаграмма коворкинга

```mermaid
erDiagram
    direction LR
    coworkingLocation["coworking_location"] {
        bigint location_id PK
        text code UK
        text name
        text address
    }
    appUser["app_user"] {
        bigint user_id PK
        text email UK
        text full_name
        text role
        bigint staff_location_id FK "Только для сотрудника"
        timestamptz created_at
    }
    room {
        bigint room_id PK
        bigint location_id FK "Часть альтернативного ключа"
        text code "Часть альтернативного ключа"
        integer capacity
    }
    equipment {
        bigint equipment_id PK
        text name UK
    }
    roomEquipment["room_equipment"] {
        bigint room_id PK, FK
        bigint equipment_id PK, FK
        integer quantity
    }
    booking {
        bigint booking_id PK
        bigint room_id FK
        bigint user_id FK
        timestamptz starts_at
        timestamptz ends_at
        text status
        text cancellation_reason
        timestamptz created_at
    }
    roomClosure["room_closure"] {
        bigint closure_id PK
        bigint room_id FK
        bigint closed_by FK
        timestamptz starts_at
        timestamptz ends_at "NULL для бессрочного закрытия"
        text reason
    }
    balanceTopup["balance_topup"] {
        bigint topup_id PK
        bigint user_id FK
        text provider_ref UK
        numeric amount
        text status
        timestamptz created_at
    }

    coworkingLocation ||..o{ room : "содержит"
    coworkingLocation |o..o{ appUser : "место работы"
    room ||--o{ roomEquipment : "имеет оснащение"
    equipment ||--o{ roomEquipment : "входит в оснащение"
    room ||..o{ booking : "бронируется"
    appUser ||..o{ booking : "бронирует"
    room ||..o{ roomClosure : "закрывается"
    appUser ||..o{ roomClosure : "оформляет закрытие"
    appUser ||..o{ balanceTopup : "пополняет баланс"
```

- `PK` обозначает первичный ключ, `FK` — внешний, `UK` — альтернативный. Альтернативный ключ помещения состоит из `location_id` и `code`.
- Многозначное оснащение помещения вынесено в `room_equipment`. Это связь `M:N` между помещениями и видами оборудования. Строка оснащения зависит от обоих родителей, а её ключ состоит из двух внешних ключей.
- У гостя и администратора связь с точкой отсутствует. Для сотрудника она обязательна.
- Для точек и помещений достаточно одного уровня, поэтому рекурсивной связи нет.
